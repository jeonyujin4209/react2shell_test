#!/bin/bash
# React2Shell 취약 환경 구축 스크립트
# AWS Lightsail Ubuntu 22.04용

set -e

echo "=========================================="
echo "React2Shell 취약 환경 구축 시작"
echo "=========================================="

# 1. Node.js 20 설치
echo "[1/4] Node.js 20 설치 중..."
curl -fsSL https://deb.nodesource.com/setup_20.x | sudo -E bash -
sudo apt-get install -y nodejs
node -v
npm -v

# 2. 작업 디렉토리 생성
echo "[2/4] 작업 디렉토리 생성..."
mkdir -p ~/react2shell-lab
cd ~/react2shell-lab

# 3. Next.js 취약 환경 (Port 3000)
echo "[3/4] Next.js 취약 환경 구축 중..."
npx --yes create-next-app@15.0.4 vuln-nextjs --typescript --tailwind --eslint --app --src-dir --no-turbopack --import-alias "@/*"
cd vuln-nextjs
npm run build
cd ..

# 4. React RSC 취약 환경 (Port 3001)
echo "[4/4] React RSC 취약 환경 구축 중..."
mkdir -p vuln-react-rsc
cd vuln-react-rsc
npm init -y
npm install react@19.0.0 react-dom@19.0.0 react-server-dom-webpack@19.0.0 express@4.18.2

# React RSC 서버 코드 생성
cat > server.js << 'EOF'
const express = require('express');
const { createFromNodeStream } = require('react-server-dom-webpack/client');

const app = express();
app.use(express.json());

// multipart/form-data 파싱을 위한 미들웨어
const Busboy = require('busboy');

app.post('/rsc', (req, res) => {
    const contentType = req.headers['content-type'] || '';

    if (contentType.includes('multipart/form-data')) {
        const busboy = Busboy({ headers: req.headers });
        const formData = new Map();

        busboy.on('field', (name, value) => {
            formData.set(name, value);
            console.log(`[RSC] Received field: ${name}`);

            // 취약한 역직렬화 시뮬레이션
            try {
                const { createFromJSONCallback } = require('react-server-dom-webpack/server');
                // 이 부분에서 취약점이 발생
                console.log('[RSC] Processing payload...');
            } catch (e) {
                console.log('[RSC] Error:', e.message);
            }
        });

        busboy.on('finish', () => {
            res.json({ status: 'processed', fields: Array.from(formData.keys()) });
        });

        req.pipe(busboy);
    } else {
        res.status(400).json({ error: 'multipart/form-data required' });
    }
});

app.get('/', (req, res) => {
    res.send(`
        <h1>React RSC 취약 서버 (CVE-2025-55182)</h1>
        <p>Port: 3001</p>
        <p>Endpoint: POST /rsc</p>
        <p>React Version: 19.0.0</p>
    `);
});

app.listen(3001, '0.0.0.0', () => {
    console.log('[React RSC] 취약 서버 실행 중: http://0.0.0.0:3001');
});
EOF

# busboy 설치 (multipart 파싱용)
npm install busboy

cd ~/react2shell-lab

echo "=========================================="
echo "구축 완료!"
echo "=========================================="
echo ""
echo "실행 방법:"
echo ""
echo "1. Next.js (Port 3000):"
echo "   cd ~/react2shell-lab/vuln-nextjs && npm start"
echo ""
echo "2. React RSC (Port 3001):"
echo "   cd ~/react2shell-lab/vuln-react-rsc && node server.js"
echo ""
echo "백그라운드 실행:"
echo "   nohup npm start > nextjs.log 2>&1 &"
echo "   nohup node server.js > rsc.log 2>&1 &"
echo ""
