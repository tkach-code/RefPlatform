# Manual runbook

Short reference. For a first deployment with explanations, see [first-deployment.md](first-deployment.md). For how the platform works, see [architecture.md](architecture.md).

Region `eu-central-1`. Commands are bash (Git Bash on Windows). `<acct>` = 12-digit AWS account ID.

## Create everything from zero

```bash
aws configure                                   # credentials of your admin IAM user/role
aws sts get-caller-identity                     # note the Arn for cluster_admin_principal_arns
```

### 1. Bootstrap (state bucket + GitHub OIDC roles)
```bash
cd terraform/s3-state                           # terraform.tfvars: github_repository = "owner/repo"
mv backend.tf backend.tf.off                    # first apply runs on local state
terraform init
terraform apply -auto-approve
terraform output                                # bucket_name = refplatform-tfstate-<acct>
mv backend.tf.off backend.tf
terraform init -migrate-state -backend-config="bucket=refplatform-tfstate-<acct>"   # state -> S3, answer "yes"
rm -f terraform.tfstate terraform.tfstate.backup
```
Later changes, from any machine: `terraform init -backend-config="bucket=refplatform-tfstate-<acct>"`, then `terraform apply`.
GitHub: variable `AWS_ACCOUNT_ID`, Environments `infra` (reviewer) and `infra-plan` (main only). See [github-readme.md](github-readme.md).

### 2. Platform (EKS, ALB, CloudFront, ECR)
Put your IAM ARN in `terraform/eks/terraform.tfvars` → `cluster_admin_principal_arns`. Then either merge to `main` and approve **infra-eks**, or:
```bash
cd terraform/eks
terraform init -backend-config="bucket=refplatform-tfstate-<acct>"
terraform apply -auto-approve                   # ~20 min
terraform output public_base_url                # https://<id>.cloudfront.net
aws eks update-kubeconfig --region eu-central-1 --name refplatform-eks
kubectl get nodes
```

### 3. Apps
Push to `main` (or run **app-simple-cms** manually). Manual alternative:
```bash
aws ecr get-login-password --region eu-central-1 | docker login --username AWS --password-stdin <acct>.dkr.ecr.eu-central-1.amazonaws.com
docker build -t <acct>.dkr.ecr.eu-central-1.amazonaws.com/refplatform/simple-cms:sha-manual01 apps/simple-cms
docker push <acct>.dkr.ecr.eu-central-1.amazonaws.com/refplatform/simple-cms:sha-manual01

cd terraform/apps/simple-cms
terraform init -backend-config="bucket=refplatform-tfstate-<acct>"
terraform apply -var="image=<acct>.dkr.ecr.eu-central-1.amazonaws.com/refplatform/simple-cms:sha-manual01"
terraform output url                            # https://<id>.cloudfront.net/simple-cms/
```
Tags are immutable: every manual push needs a new tag.

Adding another app: [apps/new-app/README.md](../apps/new-app/README.md).

### 4. simple-cms admin user (once per fresh database)
See [terraform/apps/README.md → simple-cms admin user](../terraform/apps/README.md#simple-cms-admin-user). Credentials:
```bash
cd terraform/apps/simple-cms
terraform output -raw admin_email
terraform output -raw admin_password
```

## Work from another machine

All Terraform state is in S3 and CI is configured on GitHub and AWS, so a fresh clone has everything it needs. On the new machine:

1. **Tools:** Git (Git Bash on Windows), Terraform ≥ 1.10, AWS CLI v2, kubectl, Docker, Node.js, Python.
2. **GitHub:** clone the repo, with an SSH key for that machine added to your GitHub account (or HTTPS via `gh auth login`).
3. **AWS:** `aws configure` with credentials of an IAM principal listed in `cluster_admin_principal_arns` (`terraform/eks/terraform.tfvars`). To use a different principal, add it there and apply `terraform/eks` first.
4. **Shell:** in every terminal:
   ```bash
   export AWS_REGION=eu-central-1 MSYS_NO_PATHCONV=1
   export ACCT=$(aws sts get-caller-identity --query Account --output text)
   ```
5. **kubectl:** `aws eks update-kubeconfig --region eu-central-1 --name refplatform-eks`, then `kubectl get nodes`.
6. **Terraform:** in each root you work on (`terraform/s3-state`, `terraform/eks`, `terraform/apps/<app>`):
   ```bash
   terraform init -backend-config="bucket=refplatform-tfstate-$ACCT"
   terraform plan          # should say "No changes"
   ```
7. **Local app dev (optional):** for simple-cms, create `.env.local` from `apps/simple-cms/.env example` ([apps/simple-cms/README.md](../apps/simple-cms/README.md#local-setup)).

## Useful checks
```bash
kubectl get ingress -A                          # all apps in group refplatform
kubectl -n simple-cms get pods
kubectl -n simple-cms logs deploy/simple-cms
aws elbv2 describe-load-balancers --names refplatform-alb --query 'LoadBalancers[0].DNSName'
aws ssm get-parameters-by-path --path /refplatform/platform --query 'Parameters[].[Name,Value]' --output table
terraform plan                                  # in any stack: drift after manual changes in AWS
```

## Destroy everything

Order: **apps → eks → s3-state**. The state lives in the bucket, so the bucket goes last.

1. Disable the workflows (GitHub → Actions → each `app-*` and `infra-eks` → Disable), or a push will recreate things.
2. Every app:
   ```bash
   for app in simple-cms index-app empty-login hello-app; do
     (cd terraform/apps/$app && terraform init -backend-config="bucket=refplatform-tfstate-<acct>" && terraform destroy -auto-approve -var image=unused)
   done
   kubectl get ns; kubectl get pv                # no app namespaces or volumes left
   ```
   An app that was never deployed has empty state, so its destroy is a no-op.
   In Fish, use this equivalent from the repository root:
   ```fish
   set acct (aws sts get-caller-identity --query Account --output text)
   for app in simple-cms index-app empty-login hello-app
     if pushd terraform/apps/$app
          terraform init -backend-config="bucket=refplatform-tfstate-$acct"
       and terraform destroy -auto-approve -var image=unused
       popd
     end
   end
   kubectl get ns; kubectl get pv
   ```
3. Platform (~15 min; ECR repositories are force-deleted with their images):
   ```fish
   cd terraform/eks
   set acct (aws sts get-caller-identity --query Account --output text)
   set -gx AWS_REGION eu-central-1
   terraform init -backend-config="bucket=refplatform-tfstate-$acct"
   terraform destroy -auto-approve               # needs python3 for the Ingress cleanup; rerun if "Ingress still exists"
   kubectl config delete-context arn:aws:eks:eu-central-1:$acct:cluster/refplatform-eks
   kubectl config delete-cluster arn:aws:eks:eu-central-1:$acct:cluster/refplatform-eks
   ```
4. Bootstrap. Move its state out of the bucket, then empty the versioned bucket:
   ```fish
   set -gx AWS_REGION eu-central-1
   cd terraform/s3-state
   mv backend.tf backend.tf.off
   terraform init -migrate-state                 # state S3 -> ./terraform.tfstate, answer "yes"
   cd ../..
   set acct (aws sts get-caller-identity --query Account --output text)
   set BUCKET refplatform-tfstate-$acct
   set versions (aws s3api list-object-versions --bucket "$BUCKET" --query '{Objects: Versions[].{Key:Key,VersionId:VersionId}}' --output json | string collect)
   aws s3api delete-objects --bucket "$BUCKET" --delete "$versions"
   set marker_count (aws s3api list-object-versions --bucket "$BUCKET" --query 'length(DeleteMarkers || `[]`)' --output text)
   if test "$marker_count" -gt 0
     set markers (aws s3api list-object-versions --bucket "$BUCKET" --query '{Objects: DeleteMarkers[].{Key:Key,VersionId:VersionId}}' --output json | string collect)
     aws s3api delete-objects --bucket "$BUCKET" --delete "$markers"
   end
   cd terraform/s3-state
   terraform destroy -auto-approve
   ```
5. Verify (all empty):
   ```bash
   aws eks list-clusters
   aws ecr describe-repositories --query 'repositories[].repositoryName'
   aws elbv2 describe-load-balancers --query 'LoadBalancers[].LoadBalancerName'
   aws ec2 describe-nat-gateways --filter Name=state,Values=available --query 'NatGateways[].NatGatewayId'
   aws ec2 describe-addresses --query 'Addresses[].PublicIp'
   aws ec2 describe-volumes --filters Name=status,Values=available --query 'Volumes[].VolumeId'
   aws secretsmanager list-secrets --query 'SecretList[].Name'
   aws cloudfront list-distributions --query 'DistributionList.Items[].Comment'
   aws ssm get-parameters-by-path --path /refplatform --recursive --query 'Parameters[].Name'
   aws s3 ls | grep refplatform-tfstate
   ```
   NAT gateway, Elastic IP, ALB and EKS bill by the hour.
6. Local cleanup: `terraform/s3-state/terraform.tfstate*`, every `.terraform/` folder, and rename `terraform/s3-state/backend.tf.off` back to `backend.tf` (don't commit the `.off` name).
