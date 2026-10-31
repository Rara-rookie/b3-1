#!/usr/bin/env bash
# deploy.sh 가 만든 리소스를 의존 역순으로 지우고, 과금 위험 항목이 남지 않았는지 조회로 확인한다.
#
#   bash cleanup.sh        (AWS CloudShell 서울 리전)
set -uo pipefail
export AWS_REGION=ap-northeast-2 AWS_DEFAULT_REGION=ap-northeast-2 AWS_PAGER=""
HERE=$(cd "$(dirname "$0")" && pwd)
STATE=$HERE/../state
LOGS=$HERE/../logs
mkdir -p "$LOGS"
LOG=$LOGS/03-cleanup.log
: > "$LOG"
exec > >(tee -a "$LOG") 2>&1

step() { printf '\n## %s\n' "$*"; }
try()  { printf '$ %s\n' "$*"; "$@" && echo "   [OK]" || echo "   [SKIP] 이미 없거나 실패(아래 확인 단계에서 다시 본다)"; }

echo "# b3-1 cleanup  $(date '+%F %T %Z')"
if [ -f "$STATE/resources.env" ]; then
    . "$STATE/resources.env"
else
    echo "[WARN] resources.env 가 없다. Project=b3-1 태그로 찾는다."
    PROJECT=b3-1
    INSTANCE_ID=$(aws ec2 describe-instances --filters "Name=tag:Project,Values=$PROJECT" "Name=instance-state-name,Values=pending,running,stopping,stopped" --query 'Reservations[].Instances[].InstanceId' --output text)
    VPC_ID=$(aws ec2 describe-vpcs --filters "Name=tag:Project,Values=$PROJECT" --query 'Vpcs[0].VpcId' --output text)
fi
PROJECT=${PROJECT:-b3-1}

step "1. EC2 종료(루트 EBS 는 DeleteOnTermination=true 로 함께 삭제)"
if [ -n "${INSTANCE_ID:-}" ] && [ "$INSTANCE_ID" != None ]; then
    try aws ec2 terminate-instances --instance-ids $INSTANCE_ID --query 'TerminatingInstances[].CurrentState.Name' --output text
    printf '$ aws ec2 wait instance-terminated --instance-ids %s\n' "$INSTANCE_ID"
    aws ec2 wait instance-terminated --instance-ids $INSTANCE_ID && echo "   [OK] terminated"
fi

step "2. Elastic IP 해제(할당했다면)"
for alloc in $(aws ec2 describe-addresses --filters "Name=tag:Project,Values=$PROJECT" --query 'Addresses[].AllocationId' --output text); do
    try aws ec2 release-address --allocation-id "$alloc"
done

step "3. 키페어, 보안 그룹"
try aws ec2 delete-key-pair --key-name "${KEY_NAME:-$PROJECT-key}"
[ -n "${SG_ID:-}" ] && try aws ec2 delete-security-group --group-id "$SG_ID"

step "4. 라우팅 테이블 연결 해제·삭제"
[ -n "${RTB_ASSOC_ID:-}" ] && try aws ec2 disassociate-route-table --association-id "$RTB_ASSOC_ID"
[ -n "${RTB_ID:-}" ] && try aws ec2 delete-route-table --route-table-id "$RTB_ID"

step "5. Internet Gateway 분리·삭제"
if [ -n "${IGW_ID:-}" ]; then
    try aws ec2 detach-internet-gateway --internet-gateway-id "$IGW_ID" --vpc-id "$VPC_ID"
    try aws ec2 delete-internet-gateway --internet-gateway-id "$IGW_ID"
fi

step "6. 서브넷, VPC"
[ -n "${SUBNET_ID:-}" ] && try aws ec2 delete-subnet --subnet-id "$SUBNET_ID"
[ -n "${VPC_ID:-}" ] && [ "$VPC_ID" != None ] && try aws ec2 delete-vpc --vpc-id "$VPC_ID"

step "7. 확인: Project=$PROJECT 태그 리소스가 남아 있는가(비어 있어야 한다)"
q() { printf '$ %s\n' "$1"; eval "$1"; }
q "aws ec2 describe-instances --filters Name=tag:Project,Values=$PROJECT --query 'Reservations[].Instances[].[InstanceId,State.Name]' --output text"
q "aws ec2 describe-volumes --filters Name=tag:Project,Values=$PROJECT --query 'Volumes[].[VolumeId,State]' --output text"
q "aws ec2 describe-volumes --filters Name=status,Values=available --query 'Volumes[].[VolumeId,Size]' --output text"
q "aws ec2 describe-addresses --query 'Addresses[].[PublicIp,AllocationId]' --output text"
q "aws ec2 describe-nat-gateways --filter Name=state,Values=pending,available --query 'NatGateways[].NatGatewayId' --output text"
q "aws ec2 describe-internet-gateways --filters Name=tag:Project,Values=$PROJECT --query 'InternetGateways[].InternetGatewayId' --output text"
q "aws ec2 describe-vpcs --filters Name=tag:Project,Values=$PROJECT --query 'Vpcs[].VpcId' --output text"
q "aws ec2 describe-security-groups --filters Name=tag:Project,Values=$PROJECT --query 'SecurityGroups[].GroupId' --output text"
q "aws ec2 describe-key-pairs --filters Name=key-name,Values=$PROJECT-key --query 'KeyPairs[].KeyName' --output text"

if [ -f "$STATE/resources.env" ]; then
    mv "$STATE/resources.env" "$STATE/resources.deleted-$(date +%Y%m%d-%H%M%S).env"
fi
echo
echo "[DONE] 위 확인 결과가 모두 비어 있으면 과금 위험 리소스가 남지 않았다. Billing 대시보드도 확인할 것."
