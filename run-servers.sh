#!/bin/bash
# 두 서버를 백그라운드로 실행하는 스크립트

echo "React2Shell 취약 서버 시작..."

# 기존 프로세스 종료
pkill -f "next-server" 2>/dev/null || true
pkill -f "node server.js" 2>/dev/null || true

sleep 2

# Next.js 서버 (Port 3000)
cd ~/react2shell-lab/vuln-nextjs
nohup npm start > ~/nextjs.log 2>&1 &
echo "[✓] Next.js 서버 시작됨 (Port 3000)"

# React RSC 서버 (Port 3001)
cd ~/react2shell-lab/vuln-react-rsc
nohup node server.js > ~/rsc.log 2>&1 &
echo "[✓] React RSC 서버 시작됨 (Port 3001)"

sleep 3

# 상태 확인
echo ""
echo "=========================================="
echo "서버 상태:"
echo "=========================================="
curl -s -o /dev/null -w "Next.js (3000): HTTP %{http_code}\n" http://localhost:3000 || echo "Next.js (3000): 시작 중..."
curl -s -o /dev/null -w "React RSC (3001): HTTP %{http_code}\n" http://localhost:3001 || echo "React RSC (3001): 시작 중..."

echo ""
echo "로그 확인:"
echo "  tail -f ~/nextjs.log"
echo "  tail -f ~/rsc.log"
echo ""
echo "외부 접속:"
echo "  http://43.201.253.41:3000 (Next.js)"
echo "  http://43.201.253.41:3001 (React RSC)"
