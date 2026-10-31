#!/bin/bash
# EC2 첫 부팅 때 cloud-init 이 root 로 한 번 실행한다. 진행 기록: /var/log/cloud-init-output.log
set -eux
export DEBIAN_FRONTEND=noninteractive
apt-get update -y
apt-get install -y nginx

INSTANCE_ID=$(TOKEN=$(curl -s -X PUT http://169.254.169.254/latest/api/token -H 'X-aws-ec2-metadata-token-ttl-seconds: 60'); \
              curl -s -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/instance-id)

cat > /var/www/html/index.html <<EOF
<!doctype html>
<html lang="ko"><head><meta charset="utf-8"><title>b3-1 Hello Cloud</title></head>
<body style="font-family:sans-serif;margin:3rem">
  <h1>Hello Cloud</h1>
  <p>b3-1 · VPC(10.0.0.0/16) → Public Subnet(10.0.1.0/24) → EC2(Nginx)</p>
  <p>instance: ${INSTANCE_ID}</p>
</body></html>
EOF

cat > /etc/nginx/sites-available/default <<'EOF'
server {
    listen 80 default_server;
    listen [::]:80 default_server;
    root /var/www/html;
    index index.html;

    # 외부 접속 검증(B 방식): 고정 문구 OK 와 200
    location = /health {
        default_type text/plain;
        return 200 "OK\n";
    }

    location / {
        try_files $uri $uri/ =404;
    }
}
EOF

nginx -t
systemctl enable nginx
systemctl restart nginx
