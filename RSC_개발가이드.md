# React Server Components (RSC) 완벽 가이드

## 1. RSC란?

### 한 줄 요약
> **서버에서 실행되는 React 컴포넌트**

### 기존 React vs RSC

```
[기존 React (CSR - Client Side Rendering)]
서버: HTML 껍데기 + JS 번들 전송
브라우저: JS 다운로드 → 실행 → DOM 생성 → 화면 표시

[React Server Components]
서버: 컴포넌트 실행 → 결과를 Flight 형식으로 전송
브라우저: Flight 데이터 받아서 → 바로 화면 표시
```

---

## 2. GraphQL과 비교

### 비슷한 점

| 항목 | GraphQL | RSC |
|------|---------|-----|
| 서버에서 데이터 처리 | ✅ | ✅ |
| 클라이언트로 결과 전송 | ✅ | ✅ |
| 네트워크 최적화 | ✅ | ✅ |

### 다른 점

| 항목 | GraphQL | RSC |
|------|---------|-----|
| **전송 내용** | 데이터 (JSON) | **UI + 데이터** (Flight) |
| **역할** | API 레이어 | 렌더링 레이어 |
| **스키마** | 필요함 | 불필요 |
| **사용 방식** | 쿼리 작성 | 컴포넌트 작성 |

### 비유

```
GraphQL: 식당에서 재료만 받아서 집에서 요리
RSC: 식당에서 요리까지 해서 완성된 음식 받음
```

---

## 3. RSC 개발 방법

### Next.js에서 (가장 쉬움)

```jsx
// app/page.tsx - 기본이 Server Component!
async function Page() {
  // 서버에서 실행됨 (DB 직접 접근 가능)
  const data = await db.query('SELECT * FROM users');

  return (
    <div>
      {data.map(user => <p>{user.name}</p>)}
    </div>
  );
}

export default Page;
```

### 클라이언트 컴포넌트 필요할 때

```jsx
'use client';  // ← 이거 붙이면 클라이언트 컴포넌트

import { useState } from 'react';

function Counter() {
  const [count, setCount] = useState(0);  // 상태 사용 가능

  return (
    <button onClick={() => setCount(count + 1)}>
      {count}
    </button>
  );
}
```

### 혼합 사용

```jsx
// app/page.tsx (Server Component)
import Counter from './Counter';  // Client Component

async function Page() {
  const data = await fetchData();  // 서버에서 실행

  return (
    <div>
      <h1>{data.title}</h1>      {/* 서버에서 렌더링 */}
      <Counter />                  {/* 클라이언트에서 실행 */}
    </div>
  );
}
```

---

## 4. Server Action (취약점 발생 지점)

### Server Action이란?

```jsx
// 서버에서 실행되는 함수를 클라이언트에서 호출
'use server';

async function submitForm(formData) {
  // 이 코드는 서버에서 실행됨!
  await db.insert('posts', {
    title: formData.get('title'),
    content: formData.get('content')
  });
}
```

### 사용 방법

```jsx
// app/page.tsx
import { submitForm } from './actions';

function Page() {
  return (
    <form action={submitForm}>
      <input name="title" />
      <textarea name="content" />
      <button type="submit">제출</button>
    </form>
  );
}
```

### 내부 동작

```
1. 사용자가 폼 제출
2. 브라우저가 POST 요청 + Next-Action 헤더
3. 서버가 submitForm 함수 실행
4. 결과를 Flight 형식으로 반환
   ↑
   여기서 취약점 발생!
```

---

## 5. Flight 프로토콜

### 역할

```
서버 ─── Flight ───→ 클라이언트
     (직렬화된 UI)
```

### 실제 Flight 데이터 예시

```javascript
// 서버가 보내는 Flight 스트림
0:["$","div",null,{"children":"Hello World"}]
1:["$","button",null,{"onClick":"$F1","children":"Click"}]
2:I["client-component.js","default"]

// $  = React 엘리먼트
// $F = 함수 참조
// I  = import (클라이언트 컴포넌트)
```

### 왜 JSON이 아니라 Flight인가?

```
JSON:   데이터만 표현 가능
Flight: React 컴포넌트 + 참조 + 스트리밍 지원
```

---

## 6. RSC 아키텍처

### 전체 구조

```
┌─────────────────────────────────────────────────┐
│                   브라우저                        │
│  ┌───────────────────────────────────────────┐  │
│  │         Client Components                  │  │
│  │         (useState, onClick 등)            │  │
│  └───────────────────────────────────────────┘  │
│                      ↑                          │
│                Flight 데이터                     │
│                      ↑                          │
└─────────────────────────────────────────────────┘
                       │
                    네트워크
                       │
┌─────────────────────────────────────────────────┐
│                    서버                          │
│  ┌───────────────────────────────────────────┐  │
│  │         Server Components                  │  │
│  │    (DB 접근, 파일 읽기, API 호출)          │  │
│  └───────────────────────────────────────────┘  │
│                      ↓                          │
│  ┌───────────────────────────────────────────┐  │
│  │         Flight 직렬화                      │  │
│  │   react-server-dom-webpack                │  │
│  │   ← 취약점 발생 지점!                      │  │
│  └───────────────────────────────────────────┘  │
└─────────────────────────────────────────────────┘
```

---

## 7. RSC 사용 프레임워크

| 프레임워크 | RSC 지원 | 비고 |
|-----------|---------|------|
| **Next.js 13+** | ✅ 기본 | App Router |
| **Remix** | ⚠️ 실험적 | |
| **Waku** | ✅ | 경량 프레임워크 |
| **Expo (React Native)** | ✅ | 모바일 |

### Next.js가 가장 많이 사용됨

```
Next.js = RSC의 사실상 표준 구현체
```

---

## 8. RSC vs SSR vs CSR

```
┌─────────────────────────────────────────────────────────────┐
│                        CSR (기존 React)                      │
│  서버: 빈 HTML 전송                                          │
│  클라이언트: JS로 모든 렌더링                                 │
│  단점: 초기 로딩 느림, SEO 어려움                            │
└─────────────────────────────────────────────────────────────┘

┌─────────────────────────────────────────────────────────────┐
│                        SSR                                   │
│  서버: HTML 렌더링해서 전송                                   │
│  클라이언트: HTML 받고 → JS로 hydration                      │
│  단점: 전체 페이지를 다시 렌더링                              │
└─────────────────────────────────────────────────────────────┘

┌─────────────────────────────────────────────────────────────┐
│                        RSC                                   │
│  서버: 컴포넌트 단위로 렌더링                                 │
│  클라이언트: 필요한 부분만 업데이트                           │
│  장점: 세밀한 제어, 번들 크기 감소, 스트리밍                  │
└─────────────────────────────────────────────────────────────┘
```

---

## 9. 실제 개발 예시

### 블로그 만들기

```jsx
// app/posts/page.tsx (Server Component)
import { db } from '@/lib/db';
import LikeButton from './LikeButton';

async function PostsPage() {
  // 서버에서 DB 직접 접근
  const posts = await db.post.findMany();

  return (
    <div>
      {posts.map(post => (
        <article key={post.id}>
          <h2>{post.title}</h2>
          <p>{post.content}</p>
          {/* 클라이언트 컴포넌트 (인터랙션 필요) */}
          <LikeButton postId={post.id} />
        </article>
      ))}
    </div>
  );
}
```

```jsx
// app/posts/LikeButton.tsx (Client Component)
'use client';

import { useState } from 'react';
import { likePost } from './actions';

function LikeButton({ postId }) {
  const [likes, setLikes] = useState(0);

  async function handleClick() {
    await likePost(postId);  // Server Action 호출
    setLikes(likes + 1);
  }

  return <button onClick={handleClick}>❤️ {likes}</button>;
}
```

```jsx
// app/posts/actions.ts (Server Action)
'use server';

import { db } from '@/lib/db';

export async function likePost(postId: string) {
  // 서버에서 실행됨
  await db.post.update({
    where: { id: postId },
    data: { likes: { increment: 1 } }
  });
}
```

---

## 10. 요약

### RSC = 서버에서 React 컴포넌트 실행

```
장점:
- 번들 크기 감소 (서버 코드는 클라이언트로 안 감)
- DB 직접 접근 가능
- 보안 향상 (API 키 등 서버에만 존재)

취약점:
- Flight 프로토콜 역직렬화에서 검증 미흡
- → 프로토타입 오염 → RCE
```

### GraphQL과의 차이

```
GraphQL: 데이터 페칭 레이어 (API)
RSC: 렌더링 레이어 (UI)

둘은 함께 사용 가능!
```
