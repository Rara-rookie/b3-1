# 리소스 정리 체크리스트

- 정리 일시: 2026-12-08 13:00:23 UTC
- 원본 기록: `logs/03-cleanup.log` (scripts/cleanup.sh)
- 판정: cleanup.sh 마지막 단계의 조회 결과가 비어 있으면 완료로 표시한다.

## 삭제 순서

의존 관계의 역순으로 지운다. 인스턴스가 살아 있으면 보안 그룹을, 서브넷이 남아 있으면 VPC 를 지울 수 없다.

1. EC2 종료(루트 EBS 는 DeleteOnTermination 으로 함께 삭제) → 2. Elastic IP 해제 → 3. 키페어·보안 그룹
→ 4. 라우팅 테이블 연결 해제·삭제 → 5. IGW 분리·삭제 → 6. 서브넷 → VPC

## 체크리스트

- [x] EC2 인스턴스 Terminated — i-0465b717dfc28e99b terminated 
- [x] EBS 볼륨(Project 태그) 삭제 — 조회 결과 없음
- [x] 미사용(available) EBS 볼륨 없음 — 조회 결과 없음
- [x] Elastic IP Release — 조회 결과 없음
- [x] NAT Gateway 없음(생성하지 않음) — 조회 결과 없음
- [x] Internet Gateway 분리·삭제 — 조회 결과 없음
- [x] VPC(서브넷·라우팅 테이블 포함) 삭제 — 조회 결과 없음
- [x] 보안 그룹 삭제 — 조회 결과 없음
- [x] 키페어 삭제 — 조회 결과 없음
- [x] (권장) Billing 대시보드 과금 항목 확인 — 2026-12-08 22:12 KST, 12월 예상 총합계 USD 0.00, 사용한 크레딧 US$0.00

결제 화면은 IAM 실습 사용자에게 권한이 없어 루트 계정으로 조회와 예산 설정만 했다. 리소스 생성과 삭제는 모두 `b3-1-lab` 으로 했다.
청구 금액은 최대 24시간 늦게 반영되며, 이 계정은 요금이 청구되지 않는 무료 플랜이다.

**청구서: 예상 총합계 USD 0.00**

![청구서](images/19-billing-bills.png)

**크레딧: 사용 금액 US$0.00**

![크레딧](images/20-billing-credits.png)

**전 리전 리소스(EC2 글로벌 보기): 볼륨·Elastic IP·NAT Gateway·네트워크 인터페이스·S3·RDS 0개**

VPC·서브넷·IGW 는 리전마다 있는 기본 VPC 의 것이고, 인스턴스 1개는 서울 리전의 종료된 `b3-1-web` 기록이다.
상단 오류는 구독하지 않은 Outpost 서비스의 조회 실패다.

![글로벌 보기](images/21-global-view.png)

**과금 대상 전수 조회(17개 리전 + 전역 서비스): 남은 리소스 없음**

인스턴스·볼륨·스냅샷·AMI·Elastic IP·NAT·VPC 엔드포인트·키페어·로드 밸런서·RDS·Lambda·로그 그룹·경보·시크릿·KMS 키, S3·Route 53·CloudFront 를 조회했다.

![전수 조회](images/23-cost-sweep.png)

**과금 감시: 월 1 USD 예산**

예산 `monthly-1usd` 는 크레딧 차감 전 금액이 0.01 USD, 1 USD 를 넘거나 1 USD 초과가 예상되면 메일로 알린다. 예산은 알림이며 지출을 차단하지 않는다.
요금이 청구되지 않게 하는 것은 무료 플랜(2027-06-08 까지)이므로, 유료 플랜으로 업그레이드하지 않는다.

![예산과 플랜](images/24-budget.png)

## 화면 증빙

### 삭제 전

**Project=b3-1 태그 리소스 목록과 EBS 볼륨(DeleteOnTermination)**

![Project=b3-1 태그 리소스 목록과 EBS 볼륨(DeleteOnTermination)](images/11-before-cleanup-list.png)

**EBS 볼륨 8GiB gp3**

![EBS 볼륨 8GiB gp3](images/12-console-volume.png)

### 삭제 실행

**cleanup.sh 실행 화면**

![cleanup.sh 실행 화면](images/13-cleanup-run.png)

### 삭제 후

남아 있는 VPC(172.31.0.0/16)와 IGW 는 AWS 가 계정마다 만들어 두는 **기본 VPC** 로, 이 과제에서 만든 것이 아니다.

**EC2: 인스턴스 종료됨**

![EC2: 인스턴스 종료됨](images/14-after-ec2.png)

**EBS: 볼륨 없음**

![EBS: 볼륨 없음](images/15-after-volume.png)

**Elastic IP: 없음**

![Elastic IP: 없음](images/16-after-eip.png)

**Internet Gateway: 기본 VPC 의 것만 남음**

![Internet Gateway: 기본 VPC 의 것만 남음](images/17-after-igw.png)

**VPC: 기본 VPC 만 남음**

![VPC: 기본 VPC 만 남음](images/18-after-vpc.png)

## 정리 로그

```text
# b3-1 cleanup  2026-12-08 13:00:23 UTC

## 1. EC2 종료(루트 EBS 는 DeleteOnTermination=true 로 함께 삭제)
$ aws ec2 terminate-instances --instance-ids i-0465b717dfc28e99b --query TerminatingInstances[].CurrentState.Name --output text
shutting-down
   [OK]
$ aws ec2 wait instance-terminated --instance-ids i-0465b717dfc28e99b
   [OK] terminated

## 2. Elastic IP 해제(할당했다면)

## 3. 키페어, 보안 그룹
$ aws ec2 delete-key-pair --key-name b3-1-key
{
    "Return": true,
    "KeyPairId": "key-0497c457afc82723e"
}
   [OK]
$ aws ec2 delete-security-group --group-id sg-0fd75e71a7f0e32fd
{
    "Return": true,
    "GroupId": "sg-0fd75e71a7f0e32fd"
}
   [OK]

## 4. 라우팅 테이블 연결 해제·삭제
$ aws ec2 disassociate-route-table --association-id rtbassoc-051aea5f87de3fce1
   [OK]
$ aws ec2 delete-route-table --route-table-id rtb-0371e6e71945156c5
   [OK]

## 5. Internet Gateway 분리·삭제
$ aws ec2 detach-internet-gateway --internet-gateway-id igw-096753e86a4e8b31c --vpc-id vpc-0e3a732090950cdfd
   [OK]
$ aws ec2 delete-internet-gateway --internet-gateway-id igw-096753e86a4e8b31c
   [OK]

## 6. 서브넷, VPC
$ aws ec2 delete-subnet --subnet-id subnet-0e5e89f0ddbe72153
   [OK]
$ aws ec2 delete-vpc --vpc-id vpc-0e3a732090950cdfd
   [OK]

## 7. 확인: Project=b3-1 태그 리소스가 남아 있는가(비어 있어야 한다)
$ aws ec2 describe-instances --filters Name=tag:Project,Values=b3-1 --query 'Reservations[].Instances[].[InstanceId,State.Name]' --output text
i-0465b717dfc28e99b	terminated
$ aws ec2 describe-volumes --filters Name=tag:Project,Values=b3-1 --query 'Volumes[].[VolumeId,State]' --output text
$ aws ec2 describe-volumes --filters Name=status,Values=available --query 'Volumes[].[VolumeId,Size]' --output text
$ aws ec2 describe-addresses --query 'Addresses[].[PublicIp,AllocationId]' --output text
$ aws ec2 describe-nat-gateways --filter Name=state,Values=pending,available --query 'NatGateways[].NatGatewayId' --output text
$ aws ec2 describe-internet-gateways --filters Name=tag:Project,Values=b3-1 --query 'InternetGateways[].InternetGatewayId' --output text
$ aws ec2 describe-vpcs --filters Name=tag:Project,Values=b3-1 --query 'Vpcs[].VpcId' --output text
$ aws ec2 describe-security-groups --filters Name=tag:Project,Values=b3-1 --query 'SecurityGroups[].GroupId' --output text
$ aws ec2 describe-key-pairs --filters Name=key-name,Values=b3-1-key --query 'KeyPairs[].KeyName' --output text

[DONE] 위 확인 결과가 모두 비어 있으면 과금 위험 리소스가 남지 않았다. Billing 대시보드도 확인할 것.
```
