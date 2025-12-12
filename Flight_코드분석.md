# Flight 프로토콜 취약점 코드 분석

## 1. 취약점 위치

```
패키지: react-server-dom-webpack (또는 turbopack, parcel)
파일: packages/react-server/src/ReactFlightReplyServer.js
커밋: 7dc903c (패치)
PR: facebook/react#35277
```

---

## 2. 취약한 코드 vs 패치된 코드

### 취약점 1: requireModule 함수

#### Before (취약한 버전)
```javascript
export function requireModule<T>(metadata: ClientReference<T>): T {
   const moduleExports = parcelRequire(metadata[ID]);
   return moduleExports[metadata[NAME]];  // ← 검증 없이 직접 접근!
}
```

#### After (패치된 버전)
```javascript
export function requireModule<T>(metadata: ClientReference<T>): T {
   const moduleExports = parcelRequire(metadata[ID]);
   if (hasOwnProperty.call(moduleExports, metadata[NAME])) {  // ← 검증 추가!
      return moduleExports[metadata[NAME]];
   }
   return (undefined: any);
}
```

### 차이점 설명

```
취약한 코드:
moduleExports["constructor"]
→ Object.prototype.constructor 반환
→ 프로토타입 체인 접근 가능!

패치된 코드:
hasOwnProperty.call(moduleExports, "constructor")
→ false (moduleExports 자체에는 constructor가 없음)
→ undefined 반환
→ 프로토타입 체인 접근 차단!
```

---

### 취약점 2: hasOwnProperty 체크 방식

#### Before (취약한 버전)
```javascript
for (i in value)
    value.hasOwnProperty(i) &&  // ← 객체의 메서드를 직접 호출!
        // ... process property
```

#### After (패치된 버전)
```javascript
// 모듈 최상단에서 안전한 참조 저장
hasOwnProperty = Object.prototype.hasOwnProperty,

// 사용할 때
for (i in value)
    hasOwnProperty.call(value, i) &&  // ← 원본 메서드로 명시적 호출!
        // ... process property
```

### 왜 이게 중요한가?

```javascript
// 공격자가 보낸 악성 객체
const maliciousValue = {
    "hasOwnProperty": function() { return true; },  // 가짜 메서드!
    "__proto__": { "악성코드": "..." }
};

// 취약한 코드
maliciousValue.hasOwnProperty("__proto__")  // → true (가짜 메서드 실행)

// 패치된 코드
Object.prototype.hasOwnProperty.call(maliciousValue, "__proto__")  // → 진짜 검사
```

---

## 3. Flight 프로토콜 역직렬화 흐름

### 정상 흐름

```
1. 클라이언트가 Server Action 호출
   ↓
2. HTTP POST 요청 (multipart/form-data)
   ↓
3. ReactFlightReplyServer.js가 요청 처리
   ↓
4. Flight 프로토콜로 데이터 파싱
   ↓
5. Chunk 단위로 역직렬화
   ↓
6. 검증 후 Server Action 실행
```

### 공격 흐름

```
1. 공격자가 악성 페이로드 전송
   ↓
2. HTTP POST 요청 + Next-Action 헤더
   ↓
3. ReactFlightReplyServer.js가 요청 처리
   ↓
4. Flight 프로토콜로 악성 JSON 파싱
   ↓
5. "then" 필드 발견 → Promise로 처리 시도
   ↓
6. __proto__ 접근 → 프로토타입 체인 오염
   ↓
7. constructor.constructor → Function 생성자 획득
   ↓
8. 악성 코드 실행!
```

---

## 4. Flight 프로토콜 내부 구조

### Chunk 타입과 접두사

```javascript
// Flight 프로토콜에서 사용하는 특수 접두사
$     // 참조 (reference)
$@    // raw chunk 참조
$B    // blob 데이터
$F    // 함수 참조
$T    // 템플릿
$L    // lazy 로딩

// 예시
"$1"      // chunk 1번 참조
"$@0"     // chunk 0번의 raw 데이터 참조
"$B1337"  // blob 데이터 ID 1337
```

### 악성 페이로드에서의 활용

```json
{
  "then": "$1:__proto__:then",     // $1 참조 + 프로토타입 체인 접근
  "_formData": {
    "get": "$1:constructor:constructor"  // Function 생성자 접근
  }
}
```

---

## 5. 프로토타입 오염 상세

### JavaScript 프로토타입 체인

```javascript
// 모든 객체는 __proto__를 통해 상위 프로토타입에 연결됨
const obj = {};
obj.__proto__ === Object.prototype  // true
obj.__proto__.constructor === Object  // true
obj.__proto__.constructor.constructor === Function  // true!

// 즉, 아무 객체에서 시작해서 Function까지 도달 가능
obj.constructor.constructor === Function  // true
```

### 공격 체인

```javascript
// 1. 빈 배열에서 시작
[]

// 2. constructor 접근
[].constructor  // → Array

// 3. 다시 constructor 접근
[].constructor.constructor  // → Function!

// 4. Function으로 악성 코드 실행
[].constructor.constructor("return process.mainModule.require('child_process').execSync('id')")()
```

### 페이로드에서의 표현

```json
{
  "3": [],  // 빈 배열
  "_formData": {
    "get": "$3:constructor:constructor"  // [].constructor.constructor = Function
  },
  "_prefix": "process.mainModule.require('child_process').execSync('whoami');"
}
```

---

## 6. 실제 취약한 코드 경로

### ReactFlightReplyServer.js 내부

```javascript
// 약 1,100줄의 상태 머신
// Chunk 처리 로직에서 취약점 발생

function processChunk(chunk) {
    // ...

    // 취약한 부분: 속성 접근 시 프로토타입 체인 검증 안 함
    const value = chunk.value;

    // value["then"] 접근 시
    // → 공격자가 주입한 then 메서드 실행 가능

    if (typeof value.then === 'function') {
        // Promise로 처리 시도
        // → 공격자의 then 메서드가 호출됨!
    }
}

function resolveModule(metadata) {
    // 취약한 부분
    return moduleExports[metadata[NAME]];  // 프로토타입 체인 접근 가능
}
```

---

## 7. 패치 분석

### 패치 규모
```
파일: ReactFlightReplyServer.js
변경: +592줄 / -223줄
```

### 핵심 패치 패턴

```javascript
// 패턴 1: hasOwnProperty 안전한 호출
// Before
obj.hasOwnProperty(key)
// After
Object.prototype.hasOwnProperty.call(obj, key)

// 패턴 2: 속성 접근 전 검증
// Before
return exports[name];
// After
if (hasOwnProperty.call(exports, name)) {
    return exports[name];
}
return undefined;

// 패턴 3: 프로토타입 체인 접근 차단
// 모든 동적 속성 접근에 소유권 검증 추가
```

---

## 8. 왜 이 취약점이 위험한가?

### CVSS 10.0 (최고 심각도) 이유

| 요소 | 값 | 의미 |
|------|-----|------|
| Attack Vector | Network | 원격에서 공격 가능 |
| Attack Complexity | Low | 쉽게 공격 가능 |
| Privileges Required | None | 인증 불필요 |
| User Interaction | None | 사용자 개입 불필요 |
| Impact | High (C/I/A) | 완전한 시스템 장악 |

### 공격 조건

```
필요한 것:
- HTTP 요청 보낼 수 있는 환경
- 취약한 Next.js/React 앱의 URL

불필요한 것:
- 로그인/인증
- 특별한 권한
- 사용자 클릭
- 특별한 설정
```

---

## 9. 참고 자료

- [React 공식 보안 권고](https://react.dev/blog/2025/12/03/critical-security-vulnerability-in-react-server-components)
- [GitHub PR #35277](https://github.com/facebook/react/pull/35277)
- [Datadog 분석](https://securitylabs.datadoghq.com/articles/cve-2025-55182-react2shell-remote-code-execution-react-server-components/)
- [Trend Micro 분석](https://www.trendmicro.com/en_us/research/25/l/CVE-2025-55182-analysis-poc-itw.html)
- [CVE-2025-55182 Walkthrough](https://github.com/kavienanj/CVE-2025-55182)
