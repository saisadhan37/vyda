# EKS: CloudFormation -> Terraform

Two folders:

| Folder | Purpose |
|---|---|
| `01-replica/` | Your CFT, converted 1:1 (same parameters, same SG rules, same addon pinning). Read this to learn the mapping. |
| `02-production/` | Same cluster, redesigned for production scale. Read this to learn what changes and why. |

Neither was run through `terraform validate` in my sandbox (no Terraform binary there). Run `terraform fmt -recursive && terraform init && terraform validate` first and fix anything the provider version complains about.

---

## 1. CloudFormation -> Terraform concept map

| CloudFormation | Terraform | Where to see it |
|---|---|---|
| `Parameters` | `variable` blocks | `variables.tf` |
| `AllowedValues`, `MinLength`, `ConstraintDescription` | `validation { condition, error_message }` | `variables.tf` |
| `Mappings` + `!FindInMap` | `locals` map + `local.x[key]` | `locals.tf`, `addons.tf` |
| `Conditions` + `!If` + `AWS::NoValue` | ternary `cond ? a : b`, `null`, `count`, `dynamic` blocks | `eks.tf` (log types), `node_groups.tf` (taints) |
| 5x Key/Value tag parameters + `!If` on every resource | one `map(string)` + provider `default_tags` | `variables.tf`, `providers.tf` |
| `!Ref X` (resource) / `!GetAtt X.Arn` | `aws_x.name.id` / `aws_x.name.arn` | everywhere |
| `!Sub "...${Var}..."` | `"...${var.x}..."` | `locals.tf` |
| `${AWS::Partition}` | `data "aws_partition" "current" {}` | `data.tf` |
| `DependsOn` | implicit via references, or `depends_on = [...]` | `eks.tf`, `addons.tf` |
| `Outputs` | `output` blocks | `outputs.tf` |
| Stack | State file (`terraform.tfstate`) | `backend.tf` (production) |
| Change set | `terraform plan` | - |
| Parameter types like `AWS::EC2::VPC::Id` | plain `string` (or a `data` lookup) | `variables.tf` |

### The mental-model shift
* CFN keeps state for you inside the stack. Terraform keeps it in a **state file you must store and lock yourself** (S3 in production).
* CFN creates resources with **all-in-one properties** (a role carries its `ManagedPolicyArns`). Terraform splits many of these into **separate resources** (`aws_iam_role_policy_attachment`, `aws_vpc_security_group_*_rule`). Splitting is why ordering (`depends_on`) matters more.
* `terraform plan` shows exactly what will change before anything happens. Use it in CI and require approval for prod.

---

## 2. File-by-file walkthrough (01-replica)

| File | What it holds | Notes |
|---|---|---|
| `versions.tf` | Terraform + provider version constraints | Commit `.terraform.lock.hcl` so CI uses the same provider build |
| `providers.tf` | AWS provider config + `default_tags` | `default_tags` replaces all the repeated `!If tagN` blocks |
| `variables.tf` | Every CFN parameter | `VPCCIDR` is gone (looked up from the VPC), `PrivateSubnet1/2/3` became one list, `Key1..Value5` became `extra_tags` |
| `locals.tf` | Cluster name, tag merge, addon version map | Map keys are the real addon names so `for_each` can iterate them |
| `data.tf` | Partition + VPC lookup | Data sources read, never create |
| `iam.tf` | Cluster role, node role, policy attachments | Attachments are separate resources; `for_each` creates the 4 node policies from one block |
| `security_groups.tf` | 2 SGs + 9 rules | One rule per resource. **Explicit egress rule added** (see gotcha 1) |
| `eks.tf` | Cluster, launch template, node group | `depends_on` the IAM attachments (gotcha 2) |
| `addons.tf` | coredns / kube-proxy / vpc-cni | `for_each` replaces three copy-pasted resources |
| `outputs.tf` | Endpoint, CA data, kubeconfig command | |

### Key Terraform ideas used
* **`for_each`**: one block, many resources (`toset([...])` or a map). Resource addresses become `aws_iam_role_policy_attachment.node["AmazonEKS_CNI_Policy"]`.
* **`merge()`**: combines maps; later arguments win.
* **`dynamic` blocks**: generate repeated nested blocks from a list (used for taints and `assume_role`).
* **`lifecycle`**: `precondition` (fail early with a clear message), `ignore_changes` (stop fighting autoscalers), `create_before_destroy`, `prevent_destroy`.
* **`optional()` in object types**: lets a variable object have defaults per field (`node_groups`).

---

## 3. Gotchas found while converting

1. **Default egress rule.** CFN keeps AWS's default "allow all outbound" on a new SG. Terraform deletes it. Without an explicit egress rule, nodes can't pull images or reach the API.
2. **IAM race.** CFN attaches managed policies atomically with the role. In Terraform the attachment is a separate resource, so the cluster/node group must `depends_on` it, otherwise creation can fail intermittently.
3. **Addon ordering.** The CFT had no ordering on addons. CoreDNS needs nodes, so it can sit Degraded until it times out. Replica waits for the node group; production orders them properly (vpc-cni/kube-proxy -> nodes -> coredns).
4. **Tag mismatch in the CFT.** SGs were tagged `kubernetes.io/cluster/${CustomerName}-${Environment}`, which isn't the actual cluster name (`...-${ClusterName}-eks`). Fixed in both folders.
5. **SG rule description vs reality.** `NodeSecurityGroupIngress` says "nodes talk to each other" but its source is the control-plane SG, so node-to-node isn't covered by that rule (it only works because of the VPC-CIDR rule).
6. **AL2 AMI types.** The CFT still allows `AL2_*` types, but as far as I know EKS stopped publishing AL2 AMIs for 1.33+. Selecting one on newer versions would fail. Production defaults to AL2023.
7. **`default_tags` don't reach ASG-launched instances**, so the launch template carries explicit `tag_specifications`.
8. **Launch template + node group instance types.** If the launch template sets `instance_type`, the node group must not set `instance_types`. Spot and multi-type pools need the opposite (types on the node group). Production uses the latter.
9. **Replacement triggers.** Changing `bootstrap_cluster_creator_admin_permissions` or `bootstrap_self_managed_addons` on an existing cluster forces replacement, so decide before first apply.
10. Addon versions in `locals.tf` are copied verbatim from your CFT. Verify with `aws eks describe-addon-versions`.

---

## 4. What changes for production (02-production)

| Area | CFT / replica | Production | Why |
|---|---|---|---|
| State | n/a / local | S3 backend, encrypted, versioned, `use_lockfile` | Shared, locked, recoverable state |
| Secrets in etcd | AWS-owned key | KMS CMK with rotation + `encryption_config` | Compliance (SOC 2), key control |
| API endpoint | Public, `0.0.0.0/0` default | Private by default; public requires explicit CIDRs (precondition rejects `0.0.0.0/0`) | Shrinks attack surface |
| Cluster access | Creator is admin, aws-auth style | `authentication_mode = "API"`, access entries for named admin roles | Auditable, in code, no ConfigMap edits |
| Control plane logs | Optional, default off, no retention | Always on, log group created with retention | Audit trail without unbounded cost |
| IMDS | IMDSv1 allowed, hop limit 2 | IMDSv2 required, hop limit 1 | Pods can't read node credentials |
| EBS | Unencrypted root | Encrypted gp3 root + volume tags | Compliance |
| Security groups | ~10 custom rules incl. all-protocol from VPC CIDR | EKS-managed cluster SG + one small 443 SG for approved CIDRs | Least privilege, less drift |
| Node groups | One group, one instance type | `for_each` map: system (tainted) + apps, multi-type, SPOT-ready | Isolation, cost, flexibility |
| Scaling | Terraform resets desired size each apply | `ignore_changes` on `desired_size` | Plays nicely with autoscalers |
| Node upgrades | Default | `max_unavailable_percentage = 33` | Controlled rolling updates |
| Addons | Hard-coded map, no order | Ordered, managed, optionally pinned; adds Pod Identity agent + EBS CSI | Reliable bootstrap, persistent volumes |
| AWS access for pods | n/a | EKS Pod Identity (role + association) | Simpler than IRSA |
| Multi-client | n/a | Optional `assume_role_arn`, one state key per customer/env | Fits managed-services model |

### Process guardrails to add around the code
* Pipeline: `fmt -check` -> `validate` -> `tflint` -> `trivy config` (tfsec's successor) -> `plan` -> **manual approval** -> `apply`.
* Save the plan (`-out=tfplan`) and apply that exact file.
* Separate state per customer/env/stack (network, EKS, add-ons/Helm) so a mistake can't touch everything.
* Promote the same code dev -> stg -> prod via tfvars; pin addon versions after testing in stg.
* Tag private subnets `kubernetes.io/role/internal-elb = 1` (public: `kubernetes.io/role/elb = 1`) for load balancers.
* Later options: Karpenter instead of managed node groups for autoscaling, a reusable internal module (or `terraform-aws-modules/eks`) once you understand every resource here.

---

## 5. Run order

```bash
cd 02-production   # or 01-replica
cp prod.tfvars.example prod.tfvars       # edit values (01-replica: terraform.tfvars.example)
cp backend.hcl.example backend.hcl       # production only; edit values
terraform init -backend-config=backend.hcl   # 01-replica: terraform init
terraform fmt -recursive
terraform validate
terraform plan -var-file=prod.tfvars -out=tfplan
terraform apply tfplan
$(terraform output -raw kubeconfig_command)
kubectl get nodes
kubectl get pods -n kube-system
```

Post-check: all nodes `Ready`, `coredns` / `aws-node` / `kube-proxy` / `ebs-csi-controller` pods Running, `aws eks list-addons --cluster-name <name>` shows all addons `ACTIVE`.

Rollback: `terraform destroy` is fine for a new dev cluster; for anything real, revert the code and re-plan. Don't `destroy` a cluster that holds workloads without draining first.

## 6. Security and cost checklist
* No secrets in code or tfvars (use SSM / Secrets Manager / CI variables). `*.tfvars` and `backend.hcl` are git-ignored.
* Cost: each cluster costs the EKS control plane fee plus nodes; Extended support is charged extra; the KMS key and CloudWatch logs add small recurring cost; SPOT node groups cut compute cost for fault-tolerant workloads.
