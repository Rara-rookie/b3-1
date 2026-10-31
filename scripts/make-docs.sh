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

## 1. 증상

${F}text
$(section 04-troubleshoot.log "1[.]")
${F}

"응답 없음(timeout)" 과 "연결 거부(refused)" 는 다르다. 거부는 패킷이 서버까지 가서 포트에 아무도 없다는 뜻이고,
응답 없음은 중간(보안 그룹·방화벽·라우팅)에서 패킷이 버려졌다는 뜻이다. 그래서 네트워크 경로부터 의심했다.

## 2. 가설과 검증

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
EOF
    echo "[DONE] docs/troubleshooting.md"
else
    echo "[SKIP] logs/04-troubleshoot.log 가 없다. scripts/troubleshoot.sh 실행 후 다시 만든다."
fi

# ─────────────────────────── cleanup-checklist.md ───────────────────────────
if have 03-cleanup.log && grep -q '^## 7[.] 확인' "$LOGS/03-cleanup.log"; then
    C=$LOGS/03-cleanup.log
    # 확인 단계의 조회 결과가 비어 있으면 [x]
    check() {
        local label=$1 pattern=$2 out
        out=$(awk -v pat="$pattern" '
            index($0, "$ ") == 1 && index($0, pat) { on = 1; next }
            on && (index($0, "$ ") == 1 || /^\[DONE\]/ || /^$/) { exit }
            on { print }' "$C")
        if [ -z "$out" ]; then
            echo "- [x] $label — 조회 결과 없음"
        else
            echo "- [ ] $label — 남아 있음: $(echo "$out" | tr '\n' ' ')"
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
- [ ] (권장) Billing 대시보드에서 과금 항목 확인 — 콘솔에서 직접 확인 후 체크하고 스크린샷을 ${F%??}docs/images/${F%??} 에 둔다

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
    BLOCK=$(cat <<EOF
- 선택한 검증 방식: **(B) ${F%??}GET http://$IP/health${F%??}** — 200 과 고정 문구 ${F%??}OK${F%??} 를 확인한다. (A) 브라우저 접속 ${F%??}http://$IP/${F%??} 도 함께 확인했다.
- 접속 정보: ${F%??}http://$IP/${F%??}, ${F%??}http://$IP/health${F%??} (실습 종료 후 인스턴스를 삭제해 현재는 접속되지 않는다)
- 외부 호출 결과(학습자 PC, logs/02-verify.log): ${F%??}${HEALTH:-기록 없음}${F%??} / 본문 ${F%??}${BODY:-기록 없음}${F%??}
- 스크린샷: ${F%??}docs/images/health.png${F%??}, ${F%??}docs/images/browser.png${F%??}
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
