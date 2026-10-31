#!/usr/bin/env bash
# 학습자 PC 에서 실행한다: 외부 HTTP 접속(A/B)과 SSH 접속, 인스턴스 내부 curl, 아웃바운드 통신을 확인한다.
#
#   bash verify.sh <퍼블릭 IP> <개인키 경로>
set -uo pipefail
IP=${1:?퍼블릭 IP}
KEY=${2:?개인키 경로}
HERE=$(cd "$(dirname "$0")" && pwd)
LOG=$HERE/../logs/02-verify.log
mkdir -p "$(dirname "$LOG")"
: > "$LOG"
exec > >(tee -a "$LOG") 2>&1

show() { printf '\n$ %s\n' "$*"; }
echo "# b3-1 verify  $(date '+%F %T %Z')  from $(curl -s -m 5 https://checkip.amazonaws.com)"

echo; echo "## (B) 외부에서 GET /health"
show "curl -si http://$IP/health"
curl -si -m 10 "http://$IP/health"

echo; echo "## (A) 외부에서 GET /"
show "curl -si http://$IP/"
curl -si -m 10 "http://$IP/" | head -15

echo; echo "## SSH(22) 접속과 인스턴스 내부 확인"
SSH=(ssh -i "$KEY" -o StrictHostKeyChecking=accept-new -o ConnectTimeout=10 "ubuntu@$IP")
show "ssh ubuntu@$IP '...'"
"${SSH[@]}" 'set -x
hostname; ip -4 addr show scope global | grep inet
systemctl is-active nginx
curl -s -o /dev/null -w "local  GET / -> %{http_code}\n" http://localhost/
curl -s -w "\nlocal  GET /health -> %{http_code}\n" http://localhost/health
curl -s -o /dev/null -m 10 -w "outbound https://aws.amazon.com -> %{http_code}\n" https://aws.amazon.com
ip route | head -3
df -h / | tail -1'

echo; echo "## SG 규칙 확인: 허용되지 않은 포트(8080)는 응답이 없어야 한다"
show "curl -s -m 5 http://$IP:8080/"
curl -s -m 5 "http://$IP:8080/" && echo "(열려 있음: 확인 필요)" || echo "timeout/refused -> 차단됨"
