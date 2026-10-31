# b3-1 진행 계획

## 1. 요구사항 분해

| # | 요구사항 | 구현 | 검증 |
|---|---|---|---|
| 1 | VPC 1, Public Subnet 1, IGW 연결, `0.0.0.0/0 → IGW`, 아웃바운드 가능 | `deploy.sh` 1~4 | 라우팅 테이블 조회, 인스턴스에서 `curl https://aws.amazon.com` |
| 2 | Public Subnet 에 EC2 1대, SSH 접속, Nginx 실행, 내부 curl 200 | `deploy.sh` 7~8, `user-data.sh` | `verify.sh` SSH 로 `systemctl is-active nginx`, `curl localhost` |
| 3 | SG: 80 ← 0.0.0.0/0, 22 ← 내 IP, 전체 포트 허용 금지 | `deploy.sh` 5 | 규칙 조회 표, 8080 호출 차단 확인 |
| 4 | IAM 사용자 1개, EC2/VPC/SG 범위, AdministratorAccess 금지 | `iam/lab-policy.json`, `iam-setup.sh` | `list-attached-user-policies` |
| 5 | 외부 접속 검증(A 또는 B), README 에 방식 명시 | `/health` → 200 `OK` | `verify.sh` 외부 호출, 스크린샷 |
| 6 | 리소스 정리와 근거(EC2, EBS, EIP, IGW, VPC) | `cleanup.sh` | 태그·상태 조회가 비어 있음 |
| 산출 | 아키텍처 그림, 트러블슈팅 보고서, 정리 체크리스트 | `make_architecture.py`, `make-docs.sh` | 로그 발췌로 생성 |

## 2. 설계 결정

| 결정 | 이유 |
|---|---|
| AWS CloudShell 에서 CLI 실행 | 콘솔 로그인 권한을 그대로 써서 액세스 키를 만들지 않는다 |
| 키페어는 PC 에서 만들고 공개키만 import | 개인키가 PC 밖(CloudShell, AWS)으로 나가지 않는다 |
| `MY_IP` 를 인자로 받음 | CloudShell 의 공인 IP 는 학습자 PC 와 다르다 |
| 인스턴스 유형은 프리 티어 조회 결과에서 선택 | 리전·계정마다 대상이 다르다(t3.micro 또는 t2.micro) |
| `/health` 고정 응답(B 방식) | 본문이 고정이라 자동 검증과 스크린샷 모두 명확하다 |
| 루트 볼륨 DeleteOnTermination, EIP 미사용 | 정리 누락으로 인한 과금 위험 제거 |
| 모든 리소스 `Project=b3-1` 태그 | 기록 파일을 잃어도 태그로 찾아 지운다 |
| IMDSv2 필수 | 인스턴스 메타데이터 탈취(SSRF) 위험 완화 |
| 트러블슈팅은 스크립트로 재현 | 증상·가설·검증을 실제 출력으로 남기고 누구나 같은 절차를 다시 밟게 한다 |

## 3. 단계별 실행 계획

1. IAM 관리자가 `iam-setup.sh` 로 실습 사용자 생성, 콘솔에서 비밀번호 설정
2. 실습 사용자로 콘솔 로그인, 리전 서울 확인
3. PC: 키 생성, 공인 IP 확인
4. CloudShell: 업로드 → `deploy.sh`
5. PC: `verify.sh`, 브라우저 스크린샷
6. CloudShell: `troubleshoot.sh`
7. CloudShell: `cleanup.sh`, Billing 확인
8. 로그를 합쳐 `make-docs.sh`

## 4. 위험 요소와 대응

| 위험 | 대응 |
|---|---|
| 루트 계정으로 실행 | `deploy.sh` 가 호출자 ARN 이 `:root` 면 중단 |
| SSH 를 0.0.0.0/0 으로 열어 둠 | `MY_IP` 가 없으면 시작하지 않고 `/32` 로만 허용 |
| user-data 설치 전 접속 시도로 오판 | `/health` 200 이 나올 때까지 최대 6분 대기하며 시각별로 기록 |
| 인스턴스 종료 전에 SG·VPC 삭제 시도 | `wait instance-terminated` 후 의존 역순으로 삭제 |
| 정리 누락으로 과금 | 태그·상태 조회로 잔여 확인, 체크리스트로 판정 |
| 스크립트 흐름 오류를 실제 AWS 에서야 발견 | 가짜 `aws`·`curl`·`ssh` 로 deploy → verify → troubleshoot → cleanup → make-docs 흐름을 로컬에서 먼저 돌려 확인 |
| 로그가 CloudShell 과 PC 두 곳에 나뉨 | 파일 이름을 겹치지 않게(01·03·04 CloudShell, 02 PC) 두고 합쳐서 문서 생성 |
