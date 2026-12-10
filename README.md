# b3-1. 내가 만든 웹사이트를 인터넷에 올려 누구나 쓰게 하기

서울 리전(ap-northeast-2)에 VPC → Internet Gateway → Public Subnet → Route Table → Security Group → EC2(Nginx) 를
AWS CLI 스크립트로 만들고, 외부 접속을 검증한 뒤 트러블슈팅 1건을 재현하고 리소스를 정리한다.
제출 문서(트러블슈팅 보고서, 정리 체크리스트, 이 README 의 접속 정보)는 실행 로그에서 자동으로 만든다.

![architecture](docs/architecture.png)

## 외부 접속 정보

<!-- ACCESS:START -->
- 선택한 검증 방식: **(B) `GET http://13.209.14.176/health`** — 200 과 고정 문구 `OK` 를 확인한다. (A) 브라우저 접속 `http://13.209.14.176/` 도 함께 확인했다.
- 접속 정보: `http://13.209.14.176/`, `http://13.209.14.176/health` (실습 종료 후 인스턴스를 삭제해 현재는 접속되지 않는다)
- 외부 호출 결과(학습자 PC, logs/02-verify.log): `HTTP/1.1 200 OK` / 본문 `OK`
- 검증 시각: `2026-12-08 18:24:42 KST` (서버 접속 로그의 UTC 시각과 대조할 수 있다. docs/images/09-server-ssh.png)

**(B) /health 응답 OK**

![(B) /health 응답 OK](docs/images/health.png)

**(A) 브라우저 접속 Hello Cloud**

![(A) 브라우저 접속 Hello Cloud](docs/images/browser.png)
<!-- ACCESS:END -->

**(B) 를 고른 이유**: `/health` 는 본문이 고정(`OK`)이라 스크립트로 자동 판정할 수 있고(`verify.sh`, `deploy.sh` 의 대기 루프),
페이지 내용이 바뀌어도 검증이 흔들리지 않는다. 사람이 눈으로 보는 (A) 는 `/` 의 Hello Cloud 화면으로 보완했다.

## 요구사항별 증빙

| 요구사항 | 확인한 내용 | 화면 (`docs/images/`) | 로그 |
|---|---|---|---|
| 네트워크 구성 | VPC, Public Subnet, IGW 연결, `0.0.0.0/0 → IGW` | [02](docs/images/02-deploy-network.png) · [05 VPC 리소스 맵](docs/images/05-console-vpc.png) · [06 라우팅](docs/images/06-console-routetable.png) | `01-deploy.log` |
| 컴퓨트·웹 서버 | EC2 t3.micro, SSH 접속, Nginx `active`, 내부 curl 200, 아웃바운드 200 | [03 배포 완료](docs/images/03-deploy-done.png) · [04 EC2](docs/images/04-console-ec2.png) · [09 서버 내부](docs/images/09-server-ssh.png) | `02-verify.log` |
| 보안 그룹 | 인바운드는 80(전체)·22(내 IP/32) 뿐, 8080 차단 | [07 인바운드 규칙](docs/images/07-console-securitygroup.png) | `01-deploy.log`, `02-verify.log` |
| IAM 최소권한 | 루트가 아닌 `b3-1-lab`, S3·RDS·IAM·타 리전·`m5.large` 거부, `t3.micro` 만 허용 | [01 연결된 정책](docs/images/01-iam-policy.png) · [10 거부/허용](docs/images/10-iam-least-privilege.png) · [22 IAM 콘솔](docs/images/22-iam-user.png) | |
| 외부 접속 (B, A) | `/health` 200 `OK`, `/` Hello Cloud | [health](docs/images/health.png) · [browser](docs/images/browser.png) | `02-verify.log` |
| 트러블슈팅 | 80 인바운드 누락 재현과 복구 | [08](docs/images/08-troubleshoot.png) | `04-troubleshoot.log` |
| 리소스 정리 | EC2·EBS·EIP·IGW·VPC 삭제 | 전 [11](docs/images/11-before-cleanup-list.png) · [12](docs/images/12-console-volume.png) / 실행 [13](docs/images/13-cleanup-run.png) / 후 [14](docs/images/14-after-ec2.png) · [15](docs/images/15-after-volume.png) · [16](docs/images/16-after-eip.png) · [17](docs/images/17-after-igw.png) · [18](docs/images/18-after-vpc.png) / 과금 [19](docs/images/19-billing-bills.png) · [20](docs/images/20-billing-credits.png) · [21 전 리전](docs/images/21-global-view.png) · [23 전수 조회](docs/images/23-cost-sweep.png) · [24 1달러 예산](docs/images/24-budget.png) | `03-cleanup.log` |

### 실행 로그 발췌

아래는 `logs/` 의 줄을 골라 한 줄로 줄여 옮긴 것이다. 전체 출력은 각 로그 파일에 있다.

**라우팅 테이블** (`logs/01-deploy.log`, `aws ec2 describe-route-tables`)

```text
||  10.0.0.0/16 |  local                  |  active ||
||  0.0.0.0/0   |  igw-096753e86a4e8b31c  |  active ||
```

**SSH 로 접속해 확인한 서버 안쪽** (`logs/02-verify.log`, 2026-12-08 18:24:42 KST)

```text
+ hostname                       -> ip-10-0-1-66
+ systemctl is-active nginx      -> active
local  GET /health -> 200
outbound https://aws.amazon.com -> 200
```

**정리** (`logs/03-cleanup.log`, 2026-12-08 13:00:23 UTC)

```text
$ aws ec2 terminate-instances --instance-ids i-0465b717dfc28e99b ...   shutting-down   [OK]
$ aws ec2 wait instance-terminated ...                                 [OK] terminated
$ aws ec2 delete-security-group --group-id sg-0fd75e71a7f0e32fd        "Return": true
$ aws ec2 detach-internet-gateway ... / delete-internet-gateway ...    [OK]
$ aws ec2 delete-vpc --vpc-id vpc-0e3a732090950cdfd                    [OK]
(확인 단계) 볼륨·Elastic IP·NAT·IGW·VPC·보안 그룹·키페어 조회 결과 모두 비어 있음, 인스턴스는 terminated 만 남음
```

### 아웃바운드와 보안 그룹 표기

`01-deploy.log` 의 보안 그룹 규칙 표에서 첫 열은 아웃바운드 여부(`IsEgress`)다. `True -1 0.0.0.0/0` 행은 AWS 가 기본으로 두는
**아웃바운드** 전체 허용이며, 인바운드 전체 허용 규칙은 없다.

아웃바운드가 필요한 이유는 인스턴스가 먼저 바깥으로 요청을 보내기 때문이다. 첫 부팅 때 `apt` 로 Nginx 를 내려받고,
이후 보안 패치와 외부 API 호출도 같은 경로를 쓴다. 이 경로는 서브넷 라우팅의 `0.0.0.0/0 → IGW` 와 퍼블릭 IP 가 있어야 열린다
(`verify.sh` 의 `outbound https://aws.amazon.com -> 200`). 보안 그룹은 상태 저장이므로 들어온 요청의 응답은 인바운드 규칙 없이 나간다.

## 실행 순서

스크립트는 두 곳에서 돈다. AWS 리소스를 다루는 것은 **AWS CloudShell**(콘솔에 로그인한 IAM 사용자 권한, 액세스 키 불필요),
SSH 로 접속해 보는 것은 **학습자 PC** 다. 보안 그룹이 SSH 를 PC 의 공인 IP 에서만 허용하기 때문이다.

| # | 어디서 | 명령 | 결과 |
|---|---|---|---|
| 0 | IAM 관리자의 CloudShell | 이 폴더를 zip 으로 올려 푼 뒤 `bash iam/iam-setup.sh` (한 번만) | 최소권한 사용자 `b3-1-lab`, 콘솔 비밀번호는 IAM 콘솔에서 직접 설정 |
| 1 | PC | `ssh-keygen -t ed25519 -f ~/.ssh/b3-1 -N ""` | 키페어. 개인키는 PC 에만 남는다 |
| 2 | PC 브라우저 | https://checkip.amazonaws.com | 내 공인 IP (SSH 허용 소스) |
| 3 | CloudShell | 이 폴더를 zip 으로 업로드(Actions → Upload file) 후 `unzip b3-1.zip && cd b3-1` | |
| 4 | CloudShell | `MY_IP=<2번 값> SSH_PUBKEY="<~/.ssh/b3-1.pub 내용>" bash scripts/deploy.sh` | 리소스 생성, `/health` 200 까지 대기, `logs/01-deploy.log`, `state/resources.env` |
| 5 | PC | `bash scripts/verify.sh <퍼블릭 IP> ~/.ssh/b3-1` | 외부 HTTP(A/B), SSH, 인스턴스 내부 curl 200, 아웃바운드 통신, `logs/02-verify.log` |
| 6 | PC 브라우저 | `http://<IP>/`, `http://<IP>/health` 화면 캡처 | `docs/images/browser.png`, `docs/images/health.png` |
| 7 | CloudShell | `bash scripts/troubleshoot.sh` | 80 인바운드 누락 재현 → 가설 3개 검증 → 복구, `logs/04-troubleshoot.log` |
| 8 | CloudShell | `bash scripts/cleanup.sh` | 역순 삭제와 잔여 리소스 조회, `logs/03-cleanup.log` |
| 9 | PC 또는 CloudShell | `bash scripts/make-docs.sh` | `docs/troubleshooting.md`, `docs/cleanup-checklist.md`, 이 README 의 접속 정보 |

CloudShell 에서 만든 `logs/`, `state/` 는 Actions → Download file 로 받아 이 폴더에 합친 뒤 9번을 실행한다.
PC 의 `logs/02-verify.log` 와 합쳐야 README 접속 정보에 외부 호출 결과가 들어간다.

## 제출물

| 제출물 | 위치 |
|---|---|
| 아키텍처 다이어그램 | [docs/architecture.png](docs/architecture.png) (`python docs/make_architecture.py` 로 다시 그림) |
| 웹 서비스 외부 접속 증빙 | 위 "외부 접속 정보" + `docs/images/*.png` + `logs/02-verify.log` |
| 트러블슈팅 보고서 | `docs/troubleshooting.md` (증상 → 가설 → 검증 → 조치 → 결과 → 재발방지) |
| 리소스 정리 체크리스트 | `docs/cleanup-checklist.md` |

## 만드는 리소스

| 리소스 | 설정 | 요구사항 |
|---|---|---|
| VPC | 10.0.0.0/16, DNS 호스트 이름 사용 | VPC 1개 |
| Internet Gateway | VPC 에 연결 | IGW 연결 |
| Public Subnet | 10.0.1.0/24, ap-northeast-2a, 퍼블릭 IP 자동 할당 | Public Subnet 1개 |
| Route Table | `0.0.0.0/0 → IGW`, 서브넷 연결 | 인터넷 경로 |
| Security Group | IN 80/tcp ← 0.0.0.0/0, IN 22/tcp ← 내 IP/32. 전체 포트 허용 규칙 없음 | 필요한 포트만 |
| Key Pair | PC 공개키를 import | SSH 접속 |
| EC2 | 프리 티어 micro(t3.micro 우선, 없으면 t2.micro), Ubuntu 22.04, gp3 8GiB, 종료 시 볼륨 삭제, IMDSv2 필수 | micro 1대, Nginx |
| Nginx | user-data 로 설치, `/` Hello Cloud 페이지, `/health` → 200 `OK` | 웹 서버 실행 |

모든 리소스에 `Project=b3-1` 태그를 붙인다. `cleanup.sh` 는 기록 파일이 없어도 이 태그로 찾아 지운다.

**이름 규칙**: `Name` 태그는 `b3-1-<역할>` 형식이다(`deploy.sh` 의 `tags()`). 환경을 나눠야 하면 `-dev`, `-prod` 를 뒤에 붙인다.

| 리소스 | Name |
|---|---|
| VPC, Internet Gateway | `b3-1-vpc`, `b3-1-igw` |
| Subnet, Route Table | `b3-1-public-subnet`, `b3-1-public-rt` |
| Security Group, Key Pair | `b3-1-web-sg`, `b3-1-key` |
| EC2, 루트 EBS | `b3-1-web`, `b3-1-web-root` |

## IAM 최소권한

[iam/lab-policy.json](iam/lab-policy.json)

| 문장 | 허용 | 제한 |
|---|---|---|
| ReadOnly | `ec2:Describe*`, `ec2:GetConsoleOutput`, `sts:GetCallerIdentity` | 서울 리전 |
| NetworkBuildAndCleanup | VPC·서브넷·IGW·라우팅·SG·키페어 생성/삭제, 인스턴스 종료, EIP 해제, 태그 | 서울 리전 |
| LaunchFreeTierMicroOnly | `ec2:RunInstances` | 서울 리전 + `t2.micro`, `t3.micro` 만 |
| CloudShellForCli | `cloudshell:*` | CloudShell 에서 CLI 를 쓰기 위해 |

S3·RDS·IAM 권한은 없고 `AdministratorAccess` 도 붙이지 않는다. `deploy.sh` 는 호출자가 루트 계정이면 시작하지 않는다.

### Security Group 과 IAM 의 차이

둘 다 "허용 목록"이지만 **통제하는 대상이 다르다.** 보안 그룹은 네트워크 패킷을, IAM 은 AWS API 호출을 통제한다.

| | Security Group | IAM |
|---|---|---|
| 통제 대상 | 네트워크 트래픽(어떤 출발지가 어느 포트로 인스턴스에 닿는가) | AWS API 호출(누가 어떤 리소스에 어떤 작업을 하는가) |
| 적용 단위 | 인스턴스의 네트워크 인터페이스 | 사용자·그룹·역할 |
| 기본값 | 인바운드 전부 거부, 아웃바운드 전부 허용 | 명시적 허용이 없으면 거부 |
| 규칙 평가 | 허용 규칙만 있다. 거부 규칙은 없다 | 허용과 명시적 거부가 있고, 거부가 우선한다 |
| 이번 설정 | 80 ← 0.0.0.0/0, 22 ← 내 IP/32 | 서울 리전 EC2/VPC/SG 작업, micro 인스턴스만 |
| 뚫리면 | 서버에 접속하거나 서비스가 노출된다 | 리소스를 만들고 지우고 과금을 일으킨다 |

두 계층은 **서로를 대신하지 못한다.** 예를 들어 IAM 이 `RunInstances` 를 허용해도 보안 그룹이 22 를 막으면 SSH 는 안 되고,
보안 그룹을 아무리 열어도 IAM 에 `ec2:AuthorizeSecurityGroupIngress` 가 없으면 규칙 자체를 추가할 수 없다.
이번 실습에서 두 가지를 같이 확인했다: 8080 은 보안 그룹이 막았고(`02-verify.log`), `m5.large` 는 IAM 이 막았다(`docs/images/10-iam-least-privilege.png`).

### 권한을 점진적으로 넓히는 절차

권한을 처음부터 넓게 주고 줄이지 않고, **좁게 시작해 필요가 확인될 때만 한 단계씩 넓힌다.**

1. **시작**: 조회(`Describe*`) + 과제에 꼭 필요한 작업만. 리전·인스턴스 유형 조건을 건다(`lab-policy.json`).
2. **실패 확인**: 작업이 `AccessDenied` / `UnauthorizedOperation` 으로 실패하면 오류 메시지의 **거부된 액션 이름**을 확인한다.
   메시지가 인코딩되어 있으면 `aws sts decode-authorization-message` 로 풀고, 정책 시뮬레이터로 어떤 문장이 막았는지 본다.
3. **필요성 판단**: 그 액션이 정말 과제에 필요한가를 먼저 따진다. 불필요하면 권한을 넓히지 않고 작업 방법을 바꾼다
   (예: `m5.large` 거부 → `t3.micro` 로 바꿔 해결).
4. **증분 부여**: 필요하면 `*` 가 아니라 **그 액션 하나**를 추가하고 `Resource`·`Condition`(리전, 태그, 유형)으로 범위를 묶는다.
   `AdministratorAccess` 나 `ec2:*` 로 한 번에 풀지 않는다.
5. **검증과 기록**: 같은 작업을 다시 실행해 통과하는지 확인하고, 정책 버전과 추가 사유를 남긴다.
6. **회수**: 작업이 끝나면 임시로 넓힌 권한을 되돌린다. 사용하지 않는 권한은 IAM 의 "마지막 액세스" 와 CloudTrail 기록을 근거로 정기 검토해 줄인다.

## 구성

```
b3-1/
├── scripts/
│   ├── deploy.sh        리소스 생성과 /health 대기 (CloudShell)
│   ├── user-data.sh     EC2 첫 부팅 때 Nginx 설치
│   ├── verify.sh        외부 HTTP·SSH·내부 curl·아웃바운드 확인 (PC)
│   ├── troubleshoot.sh  80 인바운드 누락 재현과 원인 검증·복구 (CloudShell)
│   ├── cleanup.sh       역순 삭제와 잔여 리소스 조회 (CloudShell)
│   └── make-docs.sh     로그로 제출 문서 생성
├── iam/                 최소권한 정책과 사용자 생성 스크립트
├── docs/                아키텍처 그림, 생성 문서, 스크린샷(images/)
├── logs/                실행 로그(01 deploy, 02 verify, 03 cleanup, 04 troubleshoot)
└── state/               만든 리소스 ID 기록(resources.env)
```

## 확장과 비용 추적

### 현재 구조의 병목

| 병목 | 이유 |
|---|---|
| 인스턴스 1대 | 장애나 재시작 때 서비스가 멈춘다(단일 장애점) |
| 가용 영역 1개 | 2a 에 문제가 생기면 대안이 없다 |
| 인스턴스의 퍼블릭 IP 로 직접 접속 | 인스턴스를 교체하면 IP 가 바뀐다. 2대로 늘려도 요청을 나눌 곳이 없다 |
| t3.micro(vCPU 2, 메모리 1GiB, CPU 크레딧 방식) | 크레딧이 떨어지면 CPU 가 제한되어 응답이 느려진다 |

### 확장을 판단하는 지표(CloudWatch)

| 지표 | 확장을 검토하는 기준(예) |
|---|---|
| `CPUUtilization` | 5분 평균이 70% 이상으로 계속된다 |
| `CPUCreditBalance` | 0 에 가까워진다 |
| 메모리·디스크 사용률(CloudWatch 에이전트) | 80% 이상이다 |
| Nginx 응답 시간, 5xx 비율 | 응답 시간이 늘고 5xx 가 증가한다 |
| `StatusCheckFailed` | 반복해서 실패한다 |

### ALB 를 넣을 때 바뀌는 것

- 인스턴스를 **서로 다른 가용 영역 2개**에 두고, ALB 는 서브넷 2개 이상에 배치한다(서브넷 추가가 필요하다).
- 보안 그룹을 둘로 나눈다. ALB 는 80/443 ← 0.0.0.0/0, 인스턴스는 80 ← **ALB 의 보안 그룹**으로 줄여 인터넷에서 인스턴스에 직접 들어오지 못하게 한다.
- 이미 만든 `/health` 를 ALB 헬스 체크 경로로 쓴다. 상태를 인스턴스에 저장하지 않아야 어느 인스턴스가 받아도 같은 응답을 준다.
- 인스턴스 수는 Auto Scaling 그룹이 위 지표로 조절하게 하고, HTTPS 는 ALB 에서 ACM 인증서로 종료한다.
- 인스턴스를 프라이빗 서브넷으로 옮기면 아웃바운드(apt 등)에 NAT Gateway 가 필요하다. NAT 는 시간당 요금과 데이터 요금이 붙어 가장 먼저 비용을 점검할 항목이다.

### 비용 추적

| 수단 | 내용 |
|---|---|
| 예산 알림 | 예산 `monthly-1usd`: 크레딧 차감 전 금액이 0.01 USD 와 1 USD 를 넘거나, 1 USD 를 넘을 것으로 예상되면 메일로 알린다(`docs/images/24-budget.png`) |
| 차단 여부 | 예산은 알림일 뿐 지출을 막지 않는다. 이 계정은 무료 플랜이라 청구가 없고, 유료 플랜으로 올리지 않는 것이 실질적인 상한이다 |
| 태그 | 모든 리소스의 `Project=b3-1` 로 비용을 묶어 본다. Cost Explorer 에서 비용 할당 태그로 활성화하면 프로젝트별 비용이 나뉜다 |
| 정기 점검 | Billing 의 청구서, 크레딧 사용량과 EC2 글로벌 보기로 남은 리소스를 본다(`docs/billing-check.md`) |
| 예상 밖 비용이 찍혔을 때 | 실행 중 EC2 → 연결 안 된 EBS·스냅샷 → Elastic IP·퍼블릭 IPv4 → NAT Gateway·로드 밸런서 → 데이터 전송 순으로 의심하고, 태그와 리전별 조회로 찾아 지운다 |

## 비용과 정리

- EC2 t3.micro·EBS 8GiB 는 프리 티어 범위다. 퍼블릭 IPv4 주소는 시간당 과금되므로 실습이 끝나면 바로 `cleanup.sh` 를 실행한다.
- Elastic IP·NAT Gateway·로드 밸런서·RDS 는 만들지 않는다. 정리 확인 단계에서 남아 있지 않은지도 조회한다.
- Billing 확인 결과와 전 리전 리소스 화면은 [정리 체크리스트](docs/cleanup-checklist.md)에 있다(기록 원본 `docs/billing-check.md`). 루트 계정은 IAM 사용자 생성, 결제·권한·잔여 리소스 조회, 예산 설정에만 쓴다.
