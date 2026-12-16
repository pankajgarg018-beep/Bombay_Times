# Deploying to AWS (ECS Fargate + Secrets Manager)

The container runs the full suite once (about 4–5 minutes), emails the report and
exits. An EventBridge schedule starts it every day at 11:30 IST. Nothing keeps
running between runs.

| File | Purpose |
|---|---|
| `../Dockerfile` | Image: Python 3.14, Playwright 1.60, headless Chromium |
| `../docker/entrypoint.sh` | Loads the secret, then runs pytest |
| `../docker/load_aws_secret.py` | Reads the JSON secret through the task's IAM role |
| `secret.example.json` | Keys to store in Secrets Manager |
| `iam-task-role-policy.json` | Lets the task read that one secret |
| `ecs-task-definition.json` | Fargate task (2 vCPU, 4 GB) |
| `../.env.example` | Same settings for a local `docker run` |

Replace `<ACCOUNT_ID>` and `<REGION>` (for example `ap-south-1`) everywhere.

## 1. Build and push the image

```bash
aws ecr create-repository --repository-name bombaytimes-tests
aws ecr get-login-password | docker login --username AWS --password-stdin <ACCOUNT_ID>.dkr.ecr.<REGION>.amazonaws.com
docker build -t bombaytimes-tests .
docker tag bombaytimes-tests <ACCOUNT_ID>.dkr.ecr.<REGION>.amazonaws.com/bombaytimes-tests:latest
docker push <ACCOUNT_ID>.dkr.ecr.<REGION>.amazonaws.com/bombaytimes-tests:latest
```

The test code is baked into the image, so rebuild and push after each change to `master`
(or add a CI pipeline that does it).

## 2. Store the email settings in Secrets Manager

Fill in `secret.example.json` with the real SMTP details (keep the filled-in copy
out of git), then:

```bash
aws secretsmanager create-secret --name bombaytimes/automation/email \
    --secret-string file://secret.json
```

Every key in the secret becomes an environment variable in the container. The
container fails at start-up (exit code 2) if it cannot read the secret.

## 3. IAM

- **Task role** `bombaytimes-tests-task-role`: trust `ecs-tasks.amazonaws.com`,
  attach `iam-task-role-policy.json`.
- **Execution role** `ecsTaskExecutionRole`: the standard
  `AmazonECSTaskExecutionRolePolicy` (pull from ECR, write CloudWatch logs).

## 4. Register the task and try it

```bash
aws ecs register-task-definition --cli-input-json file://ecs-task-definition.json
aws ecs run-task --cluster <CLUSTER> --launch-type FARGATE --task-definition bombaytimes-tests \
    --network-configuration "awsvpcConfiguration={subnets=[<SUBNET>],securityGroups=[<SG>],assignPublicIp=ENABLED}"
```

The output appears in CloudWatch Logs under `/ecs/bombaytimes-tests`.

**Network:** the task needs outbound HTTPS to www.bombaytimes.com,
www.google-analytics.com and www.googletagmanager.com, plus the SMTP host on port 587.
Use a public subnet with `assignPublicIp=ENABLED`, or a private subnet with a NAT gateway.

## 5. Schedule daily at 11:30 IST

```bash
aws scheduler create-schedule --name bombaytimes-daily \
    --schedule-expression "cron(30 11 * * ? *)" \
    --schedule-expression-timezone "Asia/Kolkata" \
    --flexible-time-window Mode=OFF \
    --target '{
      "Arn": "arn:aws:ecs:<REGION>:<ACCOUNT_ID>:cluster/<CLUSTER>",
      "RoleArn": "arn:aws:iam::<ACCOUNT_ID>:role/<SCHEDULER_ROLE>",
      "EcsParameters": {
        "TaskDefinitionArn": "arn:aws:ecs:<REGION>:<ACCOUNT_ID>:task-definition/bombaytimes-tests",
        "LaunchType": "FARGATE",
        "NetworkConfiguration": {"awsvpcConfiguration": {
          "Subnets": ["<SUBNET>"], "SecurityGroups": ["<SG>"], "AssignPublicIp": "ENABLED"}}
      }}'
```

`<SCHEDULER_ROLE>` needs `ecs:RunTask` on the task definition and `iam:PassRole`
on both task roles.

## Notes

- **Exit code:** 0 means all tests passed and 1 means some tests failed, so ECS
  shows the task as failed on those days even though the report was still emailed.
  2 means the secret could not be loaded.
- **Reports** are written inside the container and lost when it stops. The email
  carries the PDF; if copies are needed later, mount EFS on `/app/reports` or add
  an S3 upload.
- **Local run** without AWS: `cp .env.example .env`, clear `AWS_SECRET_ID`, fill
  in the email lines, then `docker run --rm --env-file .env bombaytimes-tests`.
