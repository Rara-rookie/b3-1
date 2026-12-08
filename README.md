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

**(B) /health 응답 OK**

![(B) /health 응답 OK](docs/images/health.png)

**(A) 브라우저 접속 Hello Cloud**

![(A) 브라우저 접속 Hello Cloud](docs/images/browser.png)
<!-- ACCESS:END -->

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

`01-deploy.log` 의 보안 그룹 규칙 표에서 첫 열은 아웃바운드 여부(`IsEgress`)다. `True -1 0.0.0.0/0` 행은 AWS 가 기본으로 두는
**아웃바운드** 전체 허용이며, 인바운드 전체 허용 규칙은 없다.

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

## IAM 최소권한

[iam/lab-policy.json](iam/lab-policy.json)

| 문장 | 허용 | 제한 |
|---|---|---|
| ReadOnly | `ec2:Describe*`, `ec2:GetConsoleOutput`, `sts:GetCallerIdentity` | 서울 리전 |
| NetworkBuildAndCleanup | VPC·서브넷·IGW·라우팅·SG·키페어 생성/삭제, 인스턴스 종료, EIP 해제, 태그 | 서울 리전 |
| LaunchFreeTierMicroOnly | `ec2:RunInstances` | 서울 리전 + `t2.micro`, `t3.micro` 만 |
| CloudShellForCli | `cloudshell:*` | CloudShell 에서 CLI 를 쓰기 위해 |

S3·RDS·IAM 권한은 없고 `AdministratorAccess` 도 붙이지 않는다. `deploy.sh` 는 호출자가 루트 계정이면 시작하지 않는다.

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

## 비용과 정리

- EC2 t3.micro·EBS 8GiB 는 프리 티어 범위다. 퍼블릭 IPv4 주소는 시간당 과금되므로 실습이 끝나면 바로 `cleanup.sh` 를 실행한다.
- Elastic IP·NAT Gateway·로드 밸런서·RDS 는 만들지 않는다. 정리 확인 단계에서 남아 있지 않은지도 조회한다.
- Billing 확인 결과와 전 리전 리소스 화면은 [정리 체크리스트](docs/cleanup-checklist.md)에 있다(기록 원본 `docs/billing-check.md`). 루트 계정은 IAM 사용자 생성, 결제·권한·잔여 리소스 조회, 예산 설정에만 쓴다.
