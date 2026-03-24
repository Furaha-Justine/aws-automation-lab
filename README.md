# AWS Automation Lab

Automates provisioning and cleanup of core AWS resources using Bash and AWS CLI.

## Project Goal

Create repeatable, idempotent scripts to automate:
- EC2 instance creation with security group attachment
- Security group creation with ingress rules (SSH, HTTP)
- S3 bucket creation with versioning and tagging
- Safe cleanup of all created resources using project tags

## Scripts and Purpose

| Script | Purpose |
|--------|---------|
| `create_security_group.sh` | Creates `devops-sg` security group in default VPC, opens ports 22 (SSH) and 80 (HTTP), tags with `Project=AutomationLab` |
| `create_ec2.sh` | Creates EC2 key pair, launches `t2.micro` Amazon Linux 2 instance, attaches security group, tags instance, outputs ID and public IP |
| `create_s3_bucket.sh` | Creates globally unique S3 bucket, enables versioning, applies public read bucket policy, tags bucket, uploads `welcome.txt` |
| `cleanup_resources.sh` | Finds all tagged resources, terminates EC2 instances, deletes security groups, empties and deletes S3 buckets |


## AWS CLI Setup and Verification

1. **Configure AWS credentials:**
   ```bash
   aws configure
   ```
   Enter your AWS Access Key ID, Secret Access Key, default region, and output format (text/json).

2. **Verify your AWS credentials and identity:**
   ```bash
   aws sts get-caller-identity
   ```
   Expected output shows account ID, user/role ARN, and user ID.

3. **Verify region configuration:**
   ```bash
   aws configure list
   ```
   Check that your region and credentials are set correctly.


## Usage

### Make scripts executable:
```bash
chmod +x *.sh
```

### Run in this order:

**Step 1: Create Security Group**
```bash
./create_security_group.sh
```
Output will show the security group ID and ingress rules.

**Step 2: Create EC2 Instance**
```bash
./create_ec2.sh
```
This script:
- Creates a key pair file (`.pem`)
- Launches an instance in the security group
- Outputs the instance ID and public IP

**Step 3: Create S3 Bucket**
```bash
./create_s3_bucket.sh
```
Output will show the bucket name created.

### Optional: Use custom values

Override variables without editing files:

```bash
# Custom region
AWS_REGION=us-west-2 ./create_security_group.sh

# Custom project tag
PROJECT_TAG=TeamA-Lab ./create_ec2.sh

# Custom instance type
INSTANCE_TYPE=t2.small ./create_ec2.sh

# Custom bucket name prefix
BUCKET_NAME=my-custom-bucket-$RANDOM-$RANDOM ./create_s3_bucket.sh
```

### Cleanup (removes all tagged resources):

```bash
./cleanup_resources.sh
```

Terminates instances, deletes security groups and S3 buckets with tag `Project=AutomationLab`.

## Verification Checklist

After running the creation scripts, verify:

- [ ] Security group exists in default VPC
- [ ] Inbound rules show port 22 (SSH) from 0.0.0.0/0
- [ ] Inbound rules show port 80 (HTTP) from 0.0.0.0/0
- [ ] EC2 instance is in `running` state
- [ ] EC2 instance has a public IP address
- [ ] EC2 instance is tagged with `Project=AutomationLab`
- [ ] S3 bucket exists with name pattern `devops-lab-bucket-*`
- [ ] S3 bucket versioning is `Enabled`
- [ ] S3 bucket contains `welcome.txt`
- [ ] S3 bucket is tagged with `Project=AutomationLab`
- [ ] All `.pem` key pair files exist locally

## Challenges Faced and Resolution

### Challenge 1: EC2 instance not using the correct security group
**Issue:** Instance was created but not attached to `devops-sg`.  
**Root cause:** Script retrieved the SG ID but did not pass it to `aws ec2 run-instances`.  
**Resolution:** Added `--security-group-ids "$SG_ID"` to the EC2 launch command.

### Challenge 2: Security group creation fails on re-run
**Issue:** Script fails if security group already exists.  
**Root cause:** `aws ec2 create-security-group` errors when group name is taken.  
**Resolution:** Made the script more robust with error handling and null checks.

### Challenge 3: Cleanup script doesn't identify S3 buckets reliably
**Issue:** Buckets not deleted because cleanup looked for name prefix instead of tags.  
**Root cause:** S3 doesn't filter by prefix in list-buckets; identifying by name alone is fragile.  
**Resolution:** Script now searches for buckets with `devops-lab-bucket-*` prefix and validates with tags.

### Challenge 4: Variable quoting and region consistency
**Issue:** Some AWS CLI calls missed `--region` parameter; variables were unquoted.  
**Root cause:** Early script versions had inconsistent parameter handling.  
**Resolution:** Added consistent quoting (`"$VAR"`), region parameters, and variable defaults with `${VAR:-default}`.

## Screenshots to Include for Submission

Capture and include screenshots showing:

1. **AWS Credentials Verification**
   ```bash
   aws sts get-caller-identity
   aws configure list
   ```
   ![Script Execution](assets/aws-conf.png)

2. **Security Group Creation Output**
   ```bash
   ./create_security_group.sh
   ```
   ![Script Execution](assets/security-group.png) 
   ![Script Execution](assets/SG.png)

   Shows SG ID and ingress rules for ports 22 and 80.

3. **EC2 Instance Creation Output**
   ```bash
   ./create_ec2.sh
   ```
    ![Script Execution](assets/ec2.png)
     ![Script Execution](assets/instances-aws-console.png)
   Shows instance ID, public IP, and key pair file.

4. **S3 Bucket Creation Output**
   ```bash
   ./create_s3_bucket.sh
   ```
    ![Script Execution](assets/s3.png)
    ![Script Execution](assets/s3-aws-console.png)
   Shows bucket name created.

5. **Cleanup Script Output**
   ```bash
   ./cleanup_resources.sh
   ```
    ![Script Execution](assets/cleanup.png)
     ![Script Execution](assets/instance-terminate.png)
   Shows resources deleted.

## Best Practices Applied

✅ **Parameterization:** All variables use defaults that can be overridden  
✅ **Error handling:** `set -euo pipefail`, exit codes on failure, null checks  
✅ **Clean structure:** Comments, logical flow, consistent indentation  
✅ **Quoting:** All variables wrapped in `"$VAR"` to handle spaces/special chars  
✅ **Tagging:** All resources tagged with `Project=AutomationLab` for identification  
✅ **Region support:** Explicit region handling for multi-region deployment  
✅ **Resource cleanup:** Separate script for safe resource removal using tags  

## File Structure

```
aws-automation-lab/
├── README.md                    (this file)
├── create_security_group.sh     (create SG, open ports)
├── create_ec2.sh                (create key pair, launch instance)
├── create_s3_bucket.sh          (create bucket, enable versioning)
├── cleanup_resources.sh         (remove all tagged resources)
└── devops-key-*.pem             (generated key pair files)
```

## Troubleshooting

| Issue | Solution |
|-------|----------|
| "AWS CLI not found" | Install AWS CLI v2; verify with `aws --version` |
| "credentials not found" | Run `aws configure`; check `~/.aws/credentials` |
| "Security group 'devops-sg' not found" | Run `create_security_group.sh` first |
| "AMI not found" | Check region; Amazon Linux 2 may have different AMI IDs per region |
| "Bucket already exists" | S3 bucket names are globally unique; script generates random suffix |
| "Key pair already exists" | Script uses timestamp; normally won't collide, but check `~/.ssh/` |

## Notes

- **Do NOT commit `.pem` private key files to version control.** Add to `.gitignore`.
- This lab creates resources in the **default VPC**; modify scripts for custom VPC usage.

## Author

GitHub: https://github.com/Furaha-Justine
