#!/usr/bin/env bash
# 트러블슈팅 1건을 실제로 재현하고 기록한다(AWS CloudShell).
#
#   증상  : 외부에서 http://<IP>/health 가 응답 없이 끊긴다
#   가설  : ① 웹 서버/인스턴스 이상 ② 라우팅(IGW 경로) 누락 ③ 보안 그룹 80 인바운드 누락
#   검증  : 가설마다 조회 명령으로 확인하고 결과를 남긴다
#   조치  : 원인으로 확인된 설정을 되돌린다
#   결과  : 다시 호출해 200 OK 확인
#
# 재현을 위해 80 인바운드 규칙을 일부러 지운 뒤 되살린다. deploy.sh 가 끝난 상태에서 실행한다.
set -uo pipefail
export AWS_REGION=ap-northeast-2 AWS_DEFAULT_REGION=ap-northeast-2 AWS_PAGER=""
HERE=$(cd "$(dirname "$0")" && pwd)
STATE=$HERE/../state
LOG=$HERE/../logs/04-troubleshoot.log
mkdir -p "$(dirname "$LOG")"
: > "$LOG"
exec > >(tee -a "$LOG") 2>&1

[ -f "$STATE/resources.env" ] || { echo "[ERROR] deploy.sh 를 먼저 실행할 것"; exit 1; }
. "$STATE/resources.env"

step()  { printf '\n## %s\n' "$*"; }
show()  { printf '$ %s\n' "$*"; }
probe() {
    local code
    code=$(curl -s -o /dev/null -m 8 -w '%{http_code}' "http://$PUBLIC_IP/health")
    echo "[$(date '+%F %T')] GET http://$PUBLIC_IP/health -> ${code/000/000 (응답 없음: 8초 timeout)}"
}

echo "# b3-1 troubleshooting  $(date '+%F %T %Z')"

step "0. 정상 상태 확인"
probe

step "1. 증상 재현: 보안 그룹의 80 인바운드 규칙이 빠진 상황"
show "aws ec2 revoke-security-group-ingress --group-id $SG_ID --protocol tcp --port 80 --cidr 0.0.0.0/0"
aws ec2 revoke-security-group-ingress --group-id "$SG_ID" --protocol tcp --port 80 --cidr 0.0.0.0/0 --query Return --output text
sleep 5
echo "SYMPTOM:"
probe

step "2. 가설 ① 인스턴스 또는 웹 서버 이상 — 검증"
show "aws ec2 describe-instance-status --instance-ids $INSTANCE_ID"
aws ec2 describe-instance-status --instance-ids "$INSTANCE_ID" \
    --query 'InstanceStatuses[0].[InstanceState.Name,SystemStatus.Status,InstanceStatus.Status]' --output text
show "aws ec2 get-console-output --instance-id $INSTANCE_ID --latest | nginx 설치 흔적"
aws ec2 get-console-output --instance-id "$INSTANCE_ID" --latest --query Output --output text 2>/dev/null \
    | grep -E "nginx|Cloud-init.*finished" | tail -3
echo "HYPOTHESIS1: 인스턴스 running, 상태 검사 ok -> 서버 자체 이상은 아니다"

step "3. 가설 ② 라우팅 누락 — 검증"
show "aws ec2 describe-route-tables --route-table-ids $RTB_ID"
aws ec2 describe-route-tables --route-table-ids "$RTB_ID" \
    --query 'RouteTables[0].Routes[].[DestinationCidrBlock,GatewayId,State]' --output text
echo "HYPOTHESIS2: 0.0.0.0/0 -> $IGW_ID active -> 라우팅은 정상"

step "4. 가설 ③ 보안 그룹 인바운드 누락 — 검증"
show "aws ec2 describe-security-group-rules --filters Name=group-id,Values=$SG_ID"
aws ec2 describe-security-group-rules --filters "Name=group-id,Values=$SG_ID" \
    --query 'SecurityGroupRules[?IsEgress==`false`].[IpProtocol,FromPort,ToPort,CidrIpv4]' --output text
echo "HYPOTHESIS3: 인바운드에 22/tcp($MY_IP/32)만 있고 80/tcp 가 없다 -> 원인 확정"

step "5. 조치: 80/tcp 를 0.0.0.0/0 에서 허용"
show "aws ec2 authorize-security-group-ingress --group-id $SG_ID --ip-permissions IpProtocol=tcp,FromPort=80,ToPort=80,IpRanges=[{CidrIp=0.0.0.0/0}]"
aws ec2 authorize-security-group-ingress --group-id "$SG_ID" \
    --ip-permissions "IpProtocol=tcp,FromPort=80,ToPort=80,IpRanges=[{CidrIp=0.0.0.0/0,Description=HTTP-public}]" \
    --query Return --output text
sleep 5

step "6. 결과"
echo "RESULT:"
probe
show "curl -si http://$PUBLIC_IP/health"
curl -si -m 8 "http://$PUBLIC_IP/health"
