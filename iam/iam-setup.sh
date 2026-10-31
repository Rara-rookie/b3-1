#!/usr/bin/env bash
# 실습용 최소권한 IAM 사용자를 만든다. IAM 관리 권한이 있는 계정이 CloudShell 에서 한 번만 실행한다.
#
#   bash iam-setup.sh [사용자 이름]      기본 b3-1-lab
#
# 콘솔 비밀번호는 스크립트로 만들지 않는다. 출력되는 안내대로 IAM 콘솔에서 직접 설정한다.
# AdministratorAccess 는 붙이지 않는다. 붙은 정책은 lab-policy.json(서울 리전 EC2/VPC/SG + CloudShell)뿐이다.
set -euo pipefail
export AWS_PAGER=""
USER_NAME=${1:-b3-1-lab}
POLICY_NAME=b3-1-lab-ec2-vpc-seoul
HERE=$(cd "$(dirname "$0")" && pwd)
ACCOUNT=$(aws sts get-caller-identity --query Account --output text)
POLICY_ARN="arn:aws:iam::$ACCOUNT:policy/$POLICY_NAME"

if ! aws iam get-policy --policy-arn "$POLICY_ARN" >/dev/null 2>&1; then
    aws iam create-policy --policy-name "$POLICY_NAME" --policy-document "file://$HERE/lab-policy.json" \
        --description "b3-1 lab: EC2/VPC/SG in ap-northeast-2, micro instances only" --query Policy.Arn --output text
fi
aws iam get-user --user-name "$USER_NAME" >/dev/null 2>&1 || aws iam create-user --user-name "$USER_NAME" --tags Key=Project,Value=b3-1 >/dev/null
aws iam attach-user-policy --user-name "$USER_NAME" --policy-arn "$POLICY_ARN"

echo "== $USER_NAME 에 붙은 정책(관리자 정책이 없어야 한다)"
aws iam list-attached-user-policies --user-name "$USER_NAME" --output table
echo
echo "다음은 IAM 콘솔에서 직접 한다: Users > $USER_NAME > Security credentials > Enable console access"
echo "로그인 URL: https://$ACCOUNT.signin.aws.amazon.com/console"
