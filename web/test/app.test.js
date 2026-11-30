const test = require('node:test');
const assert = require('node:assert/strict');
const http = require('node:http');

function startServer(expressApp) {
  return new Promise((resolve) => {
    const server = http.createServer(expressApp);
    server.listen(0, '127.0.0.1', () => {
      const addr = server.address();
      resolve({ server, url: `http://127.0.0.1:${addr.port}` });
    });
  });
}

test('GET /healthz and /readyz return 200', async () => {
  const app = require('../app');
  const { server, url } = await startServer(app);
  try {
    const healthRes = await fetch(`${url}/healthz`);
    assert.equal(healthRes.status, 200);
    const healthBody = await healthRes.json();
    assert.equal(healthBody.status, 'ok');
    assert.equal(healthBody.service, 'web');

    const readyRes = await fetch(`${url}/readyz`);
    assert.equal(readyRes.status, 200);
    const readyBody = await readyRes.json();
    assert.equal(readyBody.status, 'ready');
  } finally {
    server.close();
  }
});

test('GET / renders response from API tier', async () => {
  const mockApi = http.createServer((req, res) => {
    if (req.url === '/api/status') {
      res.writeHead(200, { 'Content-Type': 'application/json' });
      res.end(JSON.stringify([{ time: '2026-11-30T12:00:00Z', request_uuid: '11111111-2222-3333-4444-555555555555' }]));
      return;
    }
    res.writeHead(404);
    res.end();
  });

  await new Promise((resolve) => mockApi.listen(0, '127.0.0.1', resolve));
  const apiPort = mockApi.address().port;
  process.env.API_HOST = `http://127.0.0.1:${apiPort}`;

  delete require.cache[require.resolve('../routes/index')];
  delete require.cache[require.resolve('../app')];
  const app = require('../app');
  const { server, url } = await startServer(app);

  try {
    const res = await fetch(`${url}/`);
    assert.equal(res.status, 200);
    const html = await res.text();
    assert.match(html, /3tier App/);
    assert.match(html, /11111111-2222-3333-4444-555555555555/);
  } finally {
    server.close();
    mockApi.close();
  }
});
