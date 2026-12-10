#!/usr/bin/env bash
# logs/ 의 실행 결과로 제출 문서를 만든다.
#   docs/troubleshooting.md     <- logs/04-troubleshoot.log
#   docs/cleanup-checklist.md   <- logs/03-cleanup.log
#   README.md 의 "외부 접속 정보" 절 <- state/ 와 logs/01-deploy.log, logs/02-verify.log
set -uo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd)
LOGS=$HERE/logs
DOCS=$HERE/docs
mkdir -p "$DOCS"
F='```'

have() { [ -s "$LOGS/$1" ]; }

# docs/images/ 에 있는 화면만 문서에 넣는다. shot <파일> <설명> [문서에서 본 images 경로]
shot() {
    [ -f "$DOCS/images/$1" ] && printf '**%s**\n\n![%s](%s/%s)\n\n' "$2" "$2" "${3:-images}" "$1"
}

# 로그에서 '## 제목' 으로 시작하는 절 하나를 뽑는다.
section() {
    awk -v pat="$2" '
        $0 ~ "^## " pat { on = 1; next }
        on && /^## / { exit }
        on { print }
    ' "$LOGS/$1"
}

latest_env() {
    ls -t "$HERE"/state/resources*.env 2>/dev/null | head -1
}

# ─────────────────────────── troubleshooting.md ───────────────────────────
if have 04-troubleshoot.log && grep -q '^RESULT:' "$LOGS/04-troubleshoot.log"; then
    T=$LOGS/04-troubleshoot.log
    SYMPTOM=$(grep -A1 '^SYMPTOM:' "$T" | tail -1)
    RESULT=$(grep -A1 '^RESULT:' "$T" | tail -1)
    WHEN=$(head -1 "$T" | sed 's/^# b3-1 troubleshooting  //')
    cat > "$DOCS/troubleshooting.md" <<EOF
# 트러블슈팅 보고서

- 일시: $WHEN
- 원본 기록: ${F%??}logs/04-troubleshoot.log${F%??} (scripts/troubleshoot.sh 로 재현)

## 요약

| 항목 | 내용 |
|---|---|
| 증상(문제 상황) | 브라우저·curl 로 ${F%??}http://<퍼블릭 IP>/health${F%??} 를 호출하면 응답 없이 끊긴다. ${F%??}$SYMPTOM${F%??} |
| 원인 가설 | ① 인스턴스/웹 서버 이상 ② 퍼블릭 서브넷 라우팅(0.0.0.0/0 → IGW) 누락 ③ 보안 그룹 80 인바운드 누락 |
| 검증 방법 | ① 인스턴스 상태 검사·콘솔 출력 ② 라우팅 테이블 조회 ③ 보안 그룹 인바운드 규칙 조회 |
| 조치 내용 | 보안 그룹에 ${F%??}80/tcp <- 0.0.0.0/0${F%??} 인바운드 규칙 추가 |
| 결과 | ${F%??}$RESULT${F%??} |
| 재발 방지 | 배포 체크리스트에 "SG 인바운드: 80(0.0.0.0/0), 22(내 IP/32)만" 조회 확인을 넣고, deploy.sh 가 규칙을 표로 출력하게 한다 |

$(shot 08-troubleshoot.png "CloudShell 실행 화면: 200 → 000(재현) → 가설 검증 → 조치 → 200")

## 1. 증상

${F}text
$(section 04-troubleshoot.log "1[.]")
${F}

"응답 없음(timeout)" 과 "연결 거부(refused)" 는 다르다. 거부는 패킷이 서버까지 가서 포트에 아무도 없다는 뜻이고,
응답 없음은 중간(보안 그룹·방화벽·라우팅)에서 패킷이 버려졌다는 뜻이다. 그래서 네트워크 경로부터 의심했다.

## 2. 가설과 검증

### 타임라인(logs/04-troubleshoot.log 의 UTC 시각)

${F}text
$(grep -E '^\[[0-9-]+ [0-9:]+\] GET' "$T")
${F}

### 가설별 원본 출력 요약

| 가설 | 검증 명령 | 원본 출력의 핵심 | 판정 |
|---|---|---|---|
| ① 인스턴스·웹 서버 | ${F%??}aws ec2 describe-instance-status${F%??}, ${F%??}aws ec2 get-console-output${F%??} | $(grep -A1 'describe-instance-status' "$T" | tail -1 | tr '\t' ' ') / nginx 설치와 cloud-init 완료 | $(grep '^HYPOTHESIS1:' "$T" | sed 's/^HYPOTHESIS1: //') |
| ② 라우팅 | ${F%??}aws ec2 describe-route-tables${F%??} | ${F%??}0.0.0.0/0 igw-... active${F%??} | $(grep '^HYPOTHESIS2:' "$T" | sed 's/^HYPOTHESIS2: //') |
| ③ 보안 그룹 | ${F%??}aws ec2 describe-security-group-rules${F%??} | ${F%??}tcp 22 22 내 IP/32${F%??} 한 줄뿐 | $(grep '^HYPOTHESIS3:' "$T" | sed 's/^HYPOTHESIS3: //') |

### 가설 ① 인스턴스 또는 웹 서버 이상
${F}text
$(section 04-troubleshoot.log "2[.]")
${F}

### 가설 ② 라우팅 누락
${F}text
$(section 04-troubleshoot.log "3[.]")
${F}

### 가설 ③ 보안 그룹 인바운드 누락
${F}text
$(section 04-troubleshoot.log "4[.]")
${F}

## 3. 조치

${F}text
$(section 04-troubleshoot.log "5[.]")
${F}

## 4. 결과

${F}text
$(section 04-troubleshoot.log "6[.]")
${F}

## 5. 재발 방지

- 보안 그룹은 **상태 저장(stateful)** 이라 인바운드만 열면 응답은 자동 허용된다. 따라서 "들어오는 포트"만 체크리스트로 관리하면 된다.
- 배포 직후 ${F%??}describe-security-group-rules${F%??} 결과를 기록하고 80·22 두 규칙만 있는지 확인한다.
- SSH(22) 소스는 항상 ${F%??}내 IP/32${F%??} 로 두고, 임시로 넓혔다면 작업 직후 되돌린다.

### 포트별 허용 기준

| 포트 | 허용 소스 | 기준 |
|---|---|---|
| 80/tcp | 0.0.0.0/0 | 서비스를 쓰는 누구나 접속해야 하는 공개 포트다 |
| 22/tcp | 내 IP/32 | 관리자만 쓰는 관리용 포트다. 공개하면 무차별 대입 공격 대상이 된다 |
| 그 밖의 포트(8080, 3306 등) | 열지 않는다 | 서비스에 필요하지 않다. DB 같은 내부 포트는 소스를 보안 그룹이나 VPC 대역으로 제한한다 |

### 내 IP 가 바뀌었을 때(동적 IP)

1. 새 공인 IP 를 확인한다(${F%??}curl https://checkip.amazonaws.com${F%??}).
2. 보안 그룹 22 규칙의 소스를 새 IP/32 로 바꾼다(${F%??}authorize-security-group-ingress${F%??} 로 추가 후 이전 규칙을 ${F%??}revoke-security-group-ingress${F%??} 로 삭제). ${F%??}0.0.0.0/0${F%??} 으로 넓히지 않는다.
3. 고정 IP 가 없는 환경이면 VPN 으로 출구 IP 를 고정하거나, SSM Session Manager 로 22 포트 자체를 닫는 방식을 쓴다.

## 6. 네트워크 수준 점검 순서

서비스가 응답하지 않을 때 위쪽(경로)부터 아래쪽(프로세스) 순으로 좁힌다.

${F}text
nc -vz <퍼블릭 IP> 80                  # TCP 연결: timeout 이면 경로·보안 그룹, refused 이면 서버 포트
curl -v -m 8 http://<퍼블릭 IP>/health  # TCP 연결, 요청, 응답 단계 중 어디서 멈추는지 본다
traceroute -T -p 80 <퍼블릭 IP>        # TCP 80 경로 확인(ICMP 는 보안 그룹에서 허용하지 않는다)
ss -ltn | grep ':80 '                  # (인스턴스 안에서) Nginx 가 80 을 리슨하는지
sudo tail -n 20 /var/log/nginx/error.log
${F}

보안 그룹에 ICMP 를 열지 않았으므로 ${F%??}ping${F%??} 은 응답이 없는 것이 정상이다. 이것을 장애로 오해하지 않는다.
EOF
    echo "[DONE] docs/troubleshooting.md"
else
    echo "[SKIP] logs/04-troubleshoot.log 가 없다. scripts/troubleshoot.sh 실행 후 다시 만든다."
fi

# ─────────────────────────── cleanup-checklist.md ───────────────────────────
if have 03-cleanup.log && grep -q '^## 7[.] 확인' "$LOGS/03-cleanup.log"; then
    C=$LOGS/03-cleanup.log
    # 확인 단계(7.)의 조회 결과가 비어 있으면 [x]. 종료된 인스턴스는 기록이 잠시 남으므로 terminated 는 완료다.
    check() {
        local label=$1 pattern=$2 raw out
        raw=$(awk -v pat="$pattern" '
            /^## 7[.]/ { in7 = 1; next }
            !in7 { next }
            index($0, "$ ") == 1 { if (on) exit; if (index($0, pat)) on = 1; next }
            on && (/^\[DONE\]/ || /^$/) { exit }
            on { print }' "$C")
        out=$(printf '%s' "$raw" | grep -v 'terminated$')
        if [ -n "$out" ]; then
            echo "- [ ] $label — 남아 있음: $(echo "$out" | tr '\n' ' ')"
        elif [ -n "$raw" ]; then
            echo "- [x] $label — $(echo "$raw" | tr '\t\n' '  ')"
        else
            echo "- [x] $label — 조회 결과 없음"
        fi
    }
    WHEN=$(head -1 "$C" | sed 's/^# b3-1 cleanup  //')
    cat > "$DOCS/cleanup-checklist.md" <<EOF
# 리소스 정리 체크리스트

- 정리 일시: $WHEN
- 원본 기록: ${F%??}logs/03-cleanup.log${F%??} (scripts/cleanup.sh)
- 판정: cleanup.sh 마지막 단계의 조회 결과가 비어 있으면 완료로 표시한다.

## 삭제 순서

의존 관계의 역순으로 지운다. 인스턴스가 살아 있으면 보안 그룹을, 서브넷이 남아 있으면 VPC 를 지울 수 없다.

1. EC2 종료(루트 EBS 는 DeleteOnTermination 으로 함께 삭제) → 2. Elastic IP 해제 → 3. 키페어·보안 그룹
→ 4. 라우팅 테이블 연결 해제·삭제 → 5. IGW 분리·삭제 → 6. 서브넷 → VPC

## 체크리스트

$(check "EC2 인스턴스 Terminated" "describe-instances")
$(check "EBS 볼륨(Project 태그) 삭제" "Name=tag:Project,Values=b3-1 --query 'Volumes")
$(check "미사용(available) EBS 볼륨 없음" "Name=status,Values=available")
$(check "Elastic IP Release" "describe-addresses")
$(check "NAT Gateway 없음(생성하지 않음)" "describe-nat-gateways")
$(check "Internet Gateway 분리·삭제" "describe-internet-gateways")
$(check "VPC(서브넷·라우팅 테이블 포함) 삭제" "describe-vpcs")
$(check "보안 그룹 삭제" "describe-security-groups")
$(check "키페어 삭제" "describe-key-pairs")
$(cat "$DOCS/billing-check.md" 2>/dev/null || echo "- [ ] (권장) Billing 대시보드에서 과금 항목 확인 — 결과를 docs/billing-check.md 에 적는다")

## 화면 증빙

### 삭제 전

$(shot 11-before-cleanup-list.png "Project=b3-1 태그 리소스 목록과 EBS 볼륨(DeleteOnTermination)")

$(shot 12-console-volume.png "EBS 볼륨 8GiB gp3")

### 삭제 실행

$(shot 13-cleanup-run.png "cleanup.sh 실행 화면")

### 삭제 후

남아 있는 VPC(172.31.0.0/16)와 IGW 는 AWS 가 계정마다 만들어 두는 **기본 VPC** 로, 이 과제에서 만든 것이 아니다.

$(shot 14-after-ec2.png "EC2: 인스턴스 종료됨")

$(shot 15-after-volume.png "EBS: 볼륨 없음")

$(shot 16-after-eip.png "Elastic IP: 없음")

$(shot 17-after-igw.png "Internet Gateway: 기본 VPC 의 것만 남음")

$(shot 18-after-vpc.png "VPC: 기본 VPC 만 남음")

## 정리 로그

${F}text
$(cat "$C")
${F}
EOF
    echo "[DONE] docs/cleanup-checklist.md"
else
    echo "[SKIP] logs/03-cleanup.log 가 없다. scripts/cleanup.sh 실행 후 다시 만든다."
fi

# ─────────────────────────── README 외부 접속 정보 ───────────────────────────
ENV_FILE=$(latest_env)
if [ -n "$ENV_FILE" ] && grep -q "^PUBLIC_IP=" "$ENV_FILE" && [ -f "$HERE/README.md" ]; then
    IP=$(grep '^PUBLIC_IP=' "$ENV_FILE" | cut -d= -f2)
    HEALTH=$(grep -A3 'curl -si http://.*/health' "$LOGS/02-verify.log" 2>/dev/null | grep -m1 'HTTP/' | tr -d '\r')
    BODY=$(grep -A8 'curl -si http://.*/health' "$LOGS/02-verify.log" 2>/dev/null | grep -m1 '^OK' | tr -d '\r')
    VERIFY_AT=$(head -1 "$LOGS/02-verify.log" 2>/dev/null | sed -E 's/^# b3-1 verify +//; s/ +from .*//' | tr -d '\r')
    BLOCK=$(cat <<EOF
- 선택한 검증 방식: **(B) ${F%??}GET http://$IP/health${F%??}** — 200 과 고정 문구 ${F%??}OK${F%??} 를 확인한다. (A) 브라우저 접속 ${F%??}http://$IP/${F%??} 도 함께 확인했다.
- 접속 정보: ${F%??}http://$IP/${F%??}, ${F%??}http://$IP/health${F%??} (실습 종료 후 인스턴스를 삭제해 현재는 접속되지 않는다)
- 외부 호출 결과(학습자 PC, logs/02-verify.log): ${F%??}${HEALTH:-기록 없음}${F%??} / 본문 ${F%??}${BODY:-기록 없음}${F%??}
- 검증 시각: ${F%??}${VERIFY_AT:-기록 없음}${F%??} (서버 접속 로그의 UTC 시각과 대조할 수 있다. docs/images/09-server-ssh.png)

$(shot health.png "(B) /health 응답 OK" docs/images)

$(shot browser.png "(A) 브라우저 접속 Hello Cloud" docs/images)
EOF
)
    PYTHON=$(command -v python3 || command -v python)
    BLOCK="$BLOCK" "$PYTHON" - "$HERE/README.md" <<'PY'
import os, re, sys
path = sys.argv[1]
text = open(path, encoding="utf-8").read()
new = "<!-- ACCESS:START -->\n" + os.environ["BLOCK"] + "\n<!-- ACCESS:END -->"
text = re.sub(r"<!-- ACCESS:START -->.*?<!-- ACCESS:END -->", lambda m: new, text, flags=re.S)
open(path, "w", encoding="utf-8").write(text)
PY
    echo "[DONE] README.md 외부 접속 정보 ($IP)"
fi
