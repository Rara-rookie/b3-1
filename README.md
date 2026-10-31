# b3-1. 내가 만든 웹사이트를 인터넷에 올려 누구나 쓰게 하기

서울 리전(ap-northeast-2)에 VPC → Internet Gateway → Public Subnet → Route Table → Security Group → EC2(Nginx) 를
AWS CLI 스크립트로 만들고, 외부 접속을 검증한 뒤 트러블슈팅 1건을 재현하고 리소스를 정리한다.
제출 문서(트러블슈팅 보고서, 정리 체크리스트, 이 README 의 접속 정보)는 실행 로그에서 자동으로 만든다.

![architecture](docs/architecture.png)

## 외부 접속 정보

<!-- ACCESS:START -->
`scripts/make-docs.sh` 를 실행하면 이 절이 배포 결과(퍼블릭 IP, 선택한 검증 방식, 외부 호출 결과)로 채워진다.
검증 방식은 **(B) `GET http://<퍼블릭 IP>/health` → 200, `OK`** 를 쓴다.
<!-- ACCESS:END -->

## 실행 순서

스크립트는 두 곳에서 돈다. AWS 리소스를 다루는 것은 **AWS CloudShell**(콘솔에 로그인한 IAM 사용자 권한, 액세스 키 불필요),
SSH 로 접속해 보는 것은 **학습자 PC** 다. 보안 그룹이 SSH 를 PC 의 공인 IP 에서만 허용하기 때문이다.

| # | 어디서 | 명령 | 결과 |
|---|---|---|---|
| 0 | IAM 관리자 | `bash iam/iam-setup.sh` (한 번만) | 최소권한 사용자 `b3-1-lab`, 콘솔 비밀번호는 IAM 콘솔에서 직접 설정 |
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
- 정리 후 Billing 대시보드를 확인하고 체크리스트의 마지막 항목을 직접 체크한다.
