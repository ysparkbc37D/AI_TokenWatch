/**
 * AI 토큰 관제 PWA Service Worker (sw.js)
 * Network-First + no-cache 강제 검증: 온라인 시 항상 최신 코드/데이터 반영, 오프라인 시 캐시 폴백
 */
const CACHE_NAME = 'llm-token-vault-v7';
const PRECACHE_ASSETS = [
  './',
  './index.html',
  './gemini.html',
  './claude.html',
  './chatgpt.html',
  './dashboard.css?v=20261206',
  './js/viz.js?v=20261206',
  './js/analysis.js?v=20261206',
  './js/dashboard.js?v=20261206',
  './manifest.webmanifest',
  './icons/icon.svg',
  './icons/icon-192.png',
  './icons/icon-512.png',
  './icons/apple-touch-icon.png'
];

// 설치 단계: HTTP 10분 디스크 캐시를 우회해 최신 파일만 사전 캐시
self.addEventListener('install', (event) => {
  event.waitUntil(
    caches.open(CACHE_NAME).then((cache) => {
      return Promise.all(
        PRECACHE_ASSETS.map((url) =>
          fetch(new Request(url, { cache: 'no-cache' }))
            .then((res) => (res && res.ok ? cache.put(url, res) : null))
            .catch(() => null)
        )
      );
    }).then(() => self.skipWaiting())
  );
});

// 활성화 단계: 이전 버전 캐시 전부 정리
self.addEventListener('activate', (event) => {
  event.waitUntil(
    caches.keys().then((keys) => {
      return Promise.all(
        keys.filter((key) => key !== CACHE_NAME).map((key) => caches.delete(key))
      );
    }).then(() => self.clients.claim())
  );
});

// 요청 처리: API/데이터 + 문서/스타일/스크립트 모두 Network-First (no-cache), 정적 이미지만 Stale-While-Revalidate
self.addEventListener('fetch', (event) => {
  const req = event.request;
  if (req.method !== 'GET') return;

  const url = new URL(req.url);
  if (url.origin !== self.location.origin) return;

  const isDynamicData = url.pathname.includes('/api/') || url.pathname.includes('/data/');
  const isCodeOrDoc =
    req.mode === 'navigate' ||
    url.pathname.endsWith('/') ||
    /\.(html|css|js|webmanifest)$/i.test(url.pathname);

  if (isDynamicData || isCodeOrDoc) {
    event.respondWith(
      fetch(req, { cache: isDynamicData ? 'no-store' : 'no-cache' })
        .then((res) => {
          if (res && res.status === 200) {
            const clone = res.clone();
            caches.open(CACHE_NAME).then((cache) => cache.put(req, clone));
          }
          return res;
        })
        .catch(() =>
          caches.match(req).then((hit) => hit || caches.match(req, { ignoreSearch: true }))
        )
    );
    return;
  }

  // 아이콘 등 정적 이미지: Cache/Stale-While-Revalidate
  event.respondWith(
    caches.match(req).then((cached) => {
      const fetchPromise = fetch(req).then((networkRes) => {
        if (networkRes && networkRes.status === 200) {
          const clone = networkRes.clone();
          caches.open(CACHE_NAME).then((cache) => cache.put(req, clone));
        }
        return networkRes;
      }).catch(() => cached);

      return cached || fetchPromise;
    })
  );
});
