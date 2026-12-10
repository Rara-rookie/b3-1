# 트러블슈팅 보고서

- 일시: 2026-12-08 09:27:31 UTC
- 원본 기록: `logs/04-troubleshoot.log` (scripts/troubleshoot.sh 로 재현)

## 요약

| 항목 | 내용 |
|---|---|
| 증상(문제 상황) | 브라우저·curl 로 `http://<퍼블릭 IP>/health` 를 호출하면 응답 없이 끊긴다. `[2026-12-08 09:27:45] GET http://13.209.14.176/health -> 000 (응답 없음: 8초 timeout)` |
| 원인 가설 | ① 인스턴스/웹 서버 이상 ② 퍼블릭 서브넷 라우팅(0.0.0.0/0 → IGW) 누락 ③ 보안 그룹 80 인바운드 누락 |
| 검증 방법 | ① 인스턴스 상태 검사·콘솔 출력 ② 라우팅 테이블 조회 ③ 보안 그룹 인바운드 규칙 조회 |
| 조치 내용 | 보안 그룹에 `80/tcp <- 0.0.0.0/0` 인바운드 규칙 추가 |
| 결과 | `[2026-12-08 09:27:54] GET http://13.209.14.176/health -> 200` |
| 재발 방지 | 배포 체크리스트에 "SG 인바운드: 80(0.0.0.0/0), 22(내 IP/32)만" 조회 확인을 넣고, deploy.sh 가 규칙을 표로 출력하게 한다 |

**CloudShell 실행 화면: 200 → 000(재현) → 가설 검증 → 조치 → 200**

![CloudShell 실행 화면: 200 → 000(재현) → 가설 검증 → 조치 → 200](images/08-troubleshoot.png)

## 1. 증상

```text
$ aws ec2 revoke-security-group-ingress --group-id sg-0fd75e71a7f0e32fd --protocol tcp --port 80 --cidr 0.0.0.0/0
True
SYMPTOM:
[2026-12-08 09:27:45] GET http://13.209.14.176/health -> 000 (응답 없음: 8초 timeout)
```

"응답 없음(timeout)" 과 "연결 거부(refused)" 는 다르다. 거부는 패킷이 서버까지 가서 포트에 아무도 없다는 뜻이고,
응답 없음은 중간(보안 그룹·방화벽·라우팅)에서 패킷이 버려졌다는 뜻이다. 그래서 네트워크 경로부터 의심했다.

## 2. 가설과 검증

### 타임라인(logs/04-troubleshoot.log 의 UTC 시각)

```text
[2026-12-08 09:27:31] GET http://13.209.14.176/health -> 200
[2026-12-08 09:27:45] GET http://13.209.14.176/health -> 000 (응답 없음: 8초 timeout)
[2026-12-08 09:27:54] GET http://13.209.14.176/health -> 200
```

### 가설별 원본 출력 요약

| 가설 | 검증 명령 | 원본 출력의 핵심 | 판정 |
|---|---|---|---|
| ① 인스턴스·웹 서버 | `aws ec2 describe-instance-status`, `aws ec2 get-console-output` | running ok ok / nginx 설치와 cloud-init 완료 | 인스턴스 running, 상태 검사 ok -> 서버 자체 이상은 아니다 |
| ② 라우팅 | `aws ec2 describe-route-tables` | `0.0.0.0/0 igw-... active` | 0.0.0.0/0 -> igw-096753e86a4e8b31c active -> 라우팅은 정상 |
| ③ 보안 그룹 | `aws ec2 describe-security-group-rules` | `tcp 22 22 내 IP/32` 한 줄뿐 | 인바운드에 22/tcp(14.32.11.135/32)만 있고 80/tcp 가 없다 -> 원인 확정 |

### 가설 ① 인스턴스 또는 웹 서버 이상
```text
$ aws ec2 describe-instance-status --instance-ids i-0465b717dfc28e99b
running	ok	ok
$ aws ec2 get-console-output --instance-id i-0465b717dfc28e99b --latest | nginx 설치 흔적
[   45.695505] cloud-init[1174]: Executing: /lib/systemd/systemd-sysv-install enable nginx
[   46.378345] cloud-init[1174]: + systemctl restart nginx
[   46.537663] cloud-init[1174]: Cloud-init v. 26.1-0ubuntu1~22.04.1 finished at Tue, 08 Dec 2026 09:22:46 +0000. Datasource DataSourceEc2Local.  Up 46.53 seconds
HYPOTHESIS1: 인스턴스 running, 상태 검사 ok -> 서버 자체 이상은 아니다
```

### 가설 ② 라우팅 누락
```text
$ aws ec2 describe-route-tables --route-table-ids rtb-0371e6e71945156c5
10.0.0.0/16	local	active
0.0.0.0/0	igw-096753e86a4e8b31c	active
HYPOTHESIS2: 0.0.0.0/0 -> igw-096753e86a4e8b31c active -> 라우팅은 정상
```

### 가설 ③ 보안 그룹 인바운드 누락
```text
$ aws ec2 describe-security-group-rules --filters Name=group-id,Values=sg-0fd75e71a7f0e32fd
tcp	22	22	14.32.11.135/32
HYPOTHESIS3: 인바운드에 22/tcp(14.32.11.135/32)만 있고 80/tcp 가 없다 -> 원인 확정
```

## 3. 조치

```text
$ aws ec2 authorize-security-group-ingress --group-id sg-0fd75e71a7f0e32fd --ip-permissions IpProtocol=tcp,FromPort=80,ToPort=80,IpRanges=[{CidrIp=0.0.0.0/0}]
True
```

## 4. 결과

```text
RESULT:
[2026-12-08 09:27:54] GET http://13.209.14.176/health -> 200
$ curl -si http://13.209.14.176/health
HTTP/1.1 200 OK
Server: nginx/1.18.0 (Ubuntu)
Date: Tue, 08 Dec 2026 09:27:54 GMT
Content-Type: text/plain
Content-Length: 3
Connection: keep-alive

OK
```

## 5. 재발 방지

- 보안 그룹은 **상태 저장(stateful)** 이라 인바운드만 열면 응답은 자동 허용된다. 따라서 "들어오는 포트"만 체크리스트로 관리하면 된다.
- 배포 직후 `describe-security-group-rules` 결과를 기록하고 80·22 두 규칙만 있는지 확인한다.
- SSH(22) 소스는 항상 `내 IP/32` 로 두고, 임시로 넓혔다면 작업 직후 되돌린다.

### 포트별 허용 기준

| 포트 | 허용 소스 | 기준 |
|---|---|---|
| 80/tcp | 0.0.0.0/0 | 서비스를 쓰는 누구나 접속해야 하는 공개 포트다 |
| 22/tcp | 내 IP/32 | 관리자만 쓰는 관리용 포트다. 공개하면 무차별 대입 공격 대상이 된다 |
| 그 밖의 포트(8080, 3306 등) | 열지 않는다 | 서비스에 필요하지 않다. DB 같은 내부 포트는 소스를 보안 그룹이나 VPC 대역으로 제한한다 |

### 내 IP 가 바뀌었을 때(동적 IP)

1. 새 공인 IP 를 확인한다(`curl https://checkip.amazonaws.com`).
2. 보안 그룹 22 규칙의 소스를 새 IP/32 로 바꾼다(`authorize-security-group-ingress` 로 추가 후 이전 규칙을 `revoke-security-group-ingress` 로 삭제). `0.0.0.0/0` 으로 넓히지 않는다.
3. 고정 IP 가 없는 환경이면 VPN 으로 출구 IP 를 고정하거나, SSM Session Manager 로 22 포트 자체를 닫는 방식을 쓴다.

## 6. 네트워크 수준 점검 순서

서비스가 응답하지 않을 때 위쪽(경로)부터 아래쪽(프로세스) 순으로 좁힌다.

```text
nc -vz <퍼블릭 IP> 80                  # TCP 연결: timeout 이면 경로·보안 그룹, refused 이면 서버 포트
curl -v -m 8 http://<퍼블릭 IP>/health  # TCP 연결, 요청, 응답 단계 중 어디서 멈추는지 본다
traceroute -T -p 80 <퍼블릭 IP>        # TCP 80 경로 확인(ICMP 는 보안 그룹에서 허용하지 않는다)
ss -ltn | grep ':80 '                  # (인스턴스 안에서) Nginx 가 80 을 리슨하는지
sudo tail -n 20 /var/log/nginx/error.log
```

보안 그룹에 ICMP 를 열지 않았으므로 `ping` 은 응답이 없는 것이 정상이다. 이것을 장애로 오해하지 않는다.
