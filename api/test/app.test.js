const test = require('node:test');
const assert = require('node:assert/strict');
const http = require('node:http');
const app = require('../app');

function startServer(expressApp) {
  return new Promise((resolve) => {
    const server = http.createServer(expressApp);
    server.listen(0, '127.0.0.1', () => {
      const addr = server.address();
      resolve({ server, url: `http://127.0.0.1:${addr.port}` });
    });
  });
}

test('GET /healthz returns 200 ok', async () => {
  const { server, url } = await startServer(app);
  try {
    const res = await fetch(`${url}/healthz`);
    assert.equal(res.status, 200);
    const body = await res.json();
    assert.equal(body.status, 'ok');
    assert.equal(body.service, 'api');
  } finally {
    server.close();
  }
});

test('GET /api/status returns timestamp and request_uuid when DB succeeds', async () => {
  app.setPool({
    query: (_sql, cb) => cb(null, { rows: [{ time: '2026-11-30T12:00:00.000Z' }] })
  });
  const { server, url } = await startServer(app);
  try {
    const res = await fetch(`${url}/api/status`);
    assert.equal(res.status, 200);
    const body = await res.json();
    assert.equal(Array.isArray(body), true);
    assert.equal(body.length, 1);
    assert.equal(body[0].time, '2026-11-30T12:00:00.000Z');
    assert.match(body[0].request_uuid, /^[0-9a-f-]{36}$/i);
  } finally {
    server.close();
  }
});

test('GET /api/status returns 500 when DB query fails', async () => {
  app.setPool({
    query: (_sql, cb) => cb(new Error('connection refused'))
  });
  const { server, url } = await startServer(app);
  try {
    const res = await fetch(`${url}/api/status`);
    assert.equal(res.status, 500);
    const body = await res.json();
    assert.equal(body.error, 'Database query failed');
  } finally {
    server.close();
  }
});

test('GET /metrics exposes Prometheus metrics', async () => {
  const { server, url } = await startServer(app);
  try {
    const res = await fetch(`${url}/metrics`);
    assert.equal(res.status, 200);
    const text = await res.text();
    assert.match(text, /api_http_requests_total/);
    assert.match(text, /api_http_request_duration_seconds/);
    assert.match(text, /api_uptime_seconds/);
    assert.match(text, /nodejs_version_info/);
  } finally {
    server.close();
  }
});
