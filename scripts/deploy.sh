#!/usr/bin/env bash
# b3-1 인프라를 서울 리전에 한 번에 만든다: VPC -> IGW -> Public Subnet -> Route Table -> SG -> EC2(Nginx)
#
#   AWS CloudShell(서울 리전)에서 실행하는 것을 기본으로 한다. CloudShell 은 콘솔에 로그인한 IAM 사용자
#   권한으로 AWS CLI 를 쓰므로 액세스 키를 만들 필요가 없다.
#
#   MY_IP=203.0.113.10 SSH_PUBKEY="ssh-ed25519 AAAA..." bash deploy.sh
#
#   MY_IP       SSH(22)를 허용할 학습자 PC 의 공인 IP. CloudShell 에서 checkip 을 부르면 CloudShell 의 IP 가
#               나오므로 반드시 PC 브라우저에서 https://checkip.amazonaws.com 으로 확인한 값을 넘긴다.
#   SSH_PUBKEY  PC 에서 만든 공개키. 개인키는 PC 밖으로 나가지 않는다(키페어를 AWS 가 생성하면 개인키를 내려받아야 한다).
set -euo pipefail

export AWS_REGION=ap-northeast-2 AWS_DEFAULT_REGION=ap-northeast-2 AWS_PAGER=""
PROJECT=${PROJECT:-b3-1}
HERE=$(cd "$(dirname "$0")" && pwd)
STATE=$HERE/../state
LOGS=$HERE/../logs
mkdir -p "$STATE" "$LOGS"
LOG=$LOGS/01-deploy.log
: > "$LOG"
exec > >(tee -a "$LOG") 2>&1

die()  { echo "[ERROR] $*"; exit 1; }
step() { printf '\n## %s\n' "$*"; }
show() { printf '$ %s\n' "$*"; }
save() { echo "$1=$2" >> "$STATE/resources.env"; printf '   -> %s=%s\n' "$1" "$2"; }
tags() { echo "ResourceType=$1,Tags=[{Key=Name,Value=$PROJECT-$2},{Key=Project,Value=$PROJECT}]"; }

echo "# b3-1 deploy  $(date '+%F %T %Z')"
[ -f "$STATE/resources.env" ] && die "이미 만든 리소스 기록이 있다($STATE/resources.env). cleanup.sh 를 먼저 실행할 것"
[ -n "${MY_IP:-}" ] || die "MY_IP 가 필요하다. PC 브라우저에서 https://checkip.amazonaws.com 값을 넘길 것"
[ -n "${SSH_PUBKEY:-}" ] || die "SSH_PUBKEY 가 필요하다. PC 에서 ssh-keygen -t ed25519 로 만든 공개키 한 줄"
[[ "$MY_IP" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "MY_IP 형식이 IPv4 가 아니다: $MY_IP"

step "0. 호출자 확인(루트 계정이면 중단)"
show "aws sts get-caller-identity"
CALLER=$(aws sts get-caller-identity --query Arn --output text)
echo "$CALLER"
case "$CALLER" in *":root") die "루트 계정으로는 진행하지 않는다(과제 제약: IAM 사용자로만)";; esac
echo "PROJECT=$PROJECT" > "$STATE/resources.env"
save REGION "$AWS_REGION"
save MY_IP "$MY_IP"

step "1. VPC 10.0.0.0/16"
VPC_ID=$(aws ec2 create-vpc --cidr-block 10.0.0.0/16 --tag-specifications "$(tags vpc vpc)" --query Vpc.VpcId --output text)
save VPC_ID "$VPC_ID"
aws ec2 modify-vpc-attribute --vpc-id "$VPC_ID" --enable-dns-hostnames '{"Value":true}'

step "2. Internet Gateway 생성·연결"
IGW_ID=$(aws ec2 create-internet-gateway --tag-specifications "$(tags internet-gateway igw)" --query InternetGateway.InternetGatewayId --output text)
save IGW_ID "$IGW_ID"
aws ec2 attach-internet-gateway --vpc-id "$VPC_ID" --internet-gateway-id "$IGW_ID"

step "3. Public Subnet 10.0.1.0/24 (퍼블릭 IP 자동 할당)"
AZ=${AZ:-ap-northeast-2a}
SUBNET_ID=$(aws ec2 create-subnet --vpc-id "$VPC_ID" --cidr-block 10.0.1.0/24 --availability-zone "$AZ" \
    --tag-specifications "$(tags subnet public-subnet)" --query Subnet.SubnetId --output text)
save SUBNET_ID "$SUBNET_ID"
aws ec2 modify-subnet-attribute --subnet-id "$SUBNET_ID" --map-public-ip-on-launch

step "4. Route Table: 0.0.0.0/0 -> IGW, 서브넷 연결"
RTB_ID=$(aws ec2 create-route-table --vpc-id "$VPC_ID" --tag-specifications "$(tags route-table public-rt)" --query RouteTable.RouteTableId --output text)
save RTB_ID "$RTB_ID"
aws ec2 create-route --route-table-id "$RTB_ID" --destination-cidr-block 0.0.0.0/0 --gateway-id "$IGW_ID" >/dev/null
ASSOC_ID=$(aws ec2 associate-route-table --route-table-id "$RTB_ID" --subnet-id "$SUBNET_ID" --query AssociationId --output text)
save RTB_ASSOC_ID "$ASSOC_ID"
show "aws ec2 describe-route-tables --route-table-ids $RTB_ID"
aws ec2 describe-route-tables --route-table-ids "$RTB_ID" \
    --query 'RouteTables[0].{Routes:Routes[].[DestinationCidrBlock,GatewayId,State],Subnets:Associations[].SubnetId}' --output table

step "5. Security Group: HTTP 80 <- 0.0.0.0/0, SSH 22 <- $MY_IP/32 (그 밖에는 없음)"
SG_ID=$(aws ec2 create-security-group --group-name "$PROJECT-web-sg" --vpc-id "$VPC_ID" \
    --description "b3-1 web: HTTP from anywhere, SSH from learner IP only" \
    --tag-specifications "$(tags security-group web-sg)" --query GroupId --output text)
save SG_ID "$SG_ID"
aws ec2 authorize-security-group-ingress --group-id "$SG_ID" --ip-permissions \
    "IpProtocol=tcp,FromPort=80,ToPort=80,IpRanges=[{CidrIp=0.0.0.0/0,Description=HTTP-public}]" \
    "IpProtocol=tcp,FromPort=22,ToPort=22,IpRanges=[{CidrIp=$MY_IP/32,Description=SSH-learner-ip}]" >/dev/null
show "aws ec2 describe-security-group-rules --filters Name=group-id,Values=$SG_ID"
aws ec2 describe-security-group-rules --filters "Name=group-id,Values=$SG_ID" \
    --query 'SecurityGroupRules[].[IsEgress,IpProtocol,FromPort,ToPort,CidrIpv4,Description]' --output table

step "6. 키페어 등록(PC 공개키 가져오기)"
printf '%s\n' "$SSH_PUBKEY" > "$STATE/learner.pub"
aws ec2 import-key-pair --key-name "$PROJECT-key" --public-key-material "fileb://$STATE/learner.pub" \
    --tag-specifications "$(tags key-pair key)" --query KeyName --output text
save KEY_NAME "$PROJECT-key"

step "7. 인스턴스 유형(프리 티어)과 AMI(Ubuntu 22.04 LTS)"
FREE=$(aws ec2 describe-instance-types --filters Name=free-tier-eligible,Values=true --query 'InstanceTypes[].InstanceType' --output text)
echo "free-tier eligible: $FREE"
TYPE=t3.micro
case " $FREE " in *" t3.micro "*) TYPE=t3.micro ;; *" t2.micro "*) TYPE=t2.micro ;; esac
AMI_ID=$(aws ec2 describe-images --owners 099720109477 \
    --filters 'Name=name,Values=ubuntu/images/hvm-ssd*/ubuntu-jammy-22.04-amd64-server-*' 'Name=state,Values=available' \
    --query 'sort_by(Images,&CreationDate)[-1].[ImageId,Name]' --output text)
echo "type=$TYPE ami=$AMI_ID"
AMI_ID=${AMI_ID%%[[:space:]]*}

step "8. EC2 실행(8GiB gp3, 종료 시 볼륨 삭제, user-data 로 Nginx 설치)"
INSTANCE_ID=$(aws ec2 run-instances --image-id "$AMI_ID" --instance-type "$TYPE" \
    --subnet-id "$SUBNET_ID" --security-group-ids "$SG_ID" --key-name "$PROJECT-key" \
    --user-data "file://$HERE/user-data.sh" \
    --block-device-mappings 'DeviceName=/dev/sda1,Ebs={VolumeSize=8,VolumeType=gp3,DeleteOnTermination=true}' \
    --metadata-options HttpTokens=required \
    --tag-specifications "$(tags instance web)" "$(tags volume web-root)" \
    --query 'Instances[0].InstanceId' --output text)
save INSTANCE_ID "$INSTANCE_ID"
show "aws ec2 wait instance-running --instance-ids $INSTANCE_ID"
aws ec2 wait instance-running --instance-ids "$INSTANCE_ID"
PUBLIC_IP=$(aws ec2 describe-instances --instance-ids "$INSTANCE_ID" --query 'Reservations[0].Instances[0].PublicIpAddress' --output text)
save PUBLIC_IP "$PUBLIC_IP"
VOLUME_ID=$(aws ec2 describe-instances --instance-ids "$INSTANCE_ID" --query 'Reservations[0].Instances[0].BlockDeviceMappings[0].Ebs.VolumeId' --output text)
save VOLUME_ID "$VOLUME_ID"

step "9. 웹 서버 응답 대기(최대 6분)"
for i in $(seq 1 36); do
    code=$(curl -s -o /dev/null -m 5 -w '%{http_code}' "http://$PUBLIC_IP/health" || true)
    echo "  [$(date '+%T')] GET http://$PUBLIC_IP/health -> ${code:-timeout}"
    [ "$code" = 200 ] && break
    sleep 10
done
show "curl -si http://$PUBLIC_IP/health"
curl -si -m 5 "http://$PUBLIC_IP/health" || true
echo
show "curl -s http://$PUBLIC_IP/ | head -5"
curl -s -m 5 "http://$PUBLIC_IP/" | head -5 || true

step "완료"
cat "$STATE/resources.env"
echo "PC 에서 검증: bash scripts/verify.sh $PUBLIC_IP <개인키 경로>"
echo "정리       : bash scripts/cleanup.sh"
