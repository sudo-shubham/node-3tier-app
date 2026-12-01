var express = require('express');
var uuid = require('node-uuid');
var { Pool } = require('pg');

var app = express();

var metrics = {
  requestsTotal: 0,
  errorsTotal: 0,
  startedAt: Date.now()
};

var pool = null;
function getPool() {
  if (!pool) {
    pool = new Pool({
      user: process.env.DBUSER,
      database: process.env.DB,
      password: process.env.DBPASS,
      host: process.env.DBHOST,
      port: process.env.DBPORT ? parseInt(process.env.DBPORT, 10) : 5432,
      max: 10,
      idleTimeoutMillis: 30000,
      connectionTimeoutMillis: 5000,
      ssl: process.env.DB_SSL === 'true' ? { rejectUnauthorized: false } : false
    });
  }
  return pool;
}

// Structured JSON request logging to stdout for centralized log collection
app.use(function(req, res, next) {
  var start = Date.now();
  res.on('finish', function() {
    metrics.requestsTotal += 1;
    if (res.statusCode >= 500) {
      metrics.errorsTotal += 1;
    }
    console.log(JSON.stringify({
      timestamp: new Date().toISOString(),
      service: 'api',
      method: req.method,
      path: req.originalUrl,
      status: res.statusCode,
      duration_ms: Date.now() - start
    }));
  });
  next();
});

// Liveness probe
app.get('/healthz', function(req, res) {
  res.status(200).json({ status: 'ok', service: 'api' });
});

// Readiness probe (checks DB connectivity)
app.get('/readyz', function(req, res) {
  getPool().query('SELECT 1', function(err) {
    if (err) {
      return res.status(503).json({ status: 'not_ready', error: err.message });
    }
    res.status(200).json({ status: 'ready', service: 'api' });
  });
});

// Prometheus-compatible metrics endpoint
app.get('/metrics', function(req, res) {
  var uptimeSec = Math.floor((Date.now() - metrics.startedAt) / 1000);
  res.set('Content-Type', 'text/plain; version=0.0.4');
  res.status(200).send(
    '# HELP api_http_requests_total Total HTTP requests\n' +
    '# TYPE api_http_requests_total counter\n' +
    'api_http_requests_total ' + metrics.requestsTotal + '\n' +
    '# HELP api_http_errors_total Total HTTP 5xx responses\n' +
    '# TYPE api_http_errors_total counter\n' +
    'api_http_errors_total ' + metrics.errorsTotal + '\n' +
    '# HELP api_uptime_seconds Process uptime in seconds\n' +
    '# TYPE api_uptime_seconds gauge\n' +
    'api_uptime_seconds ' + uptimeSec + '\n'
  );
});

// Main API status route
app.get('/api/status', function(req, res) {
  getPool().query('SELECT now() as time', function(err, result) {
    if (err) {
      console.error(JSON.stringify({
        timestamp: new Date().toISOString(),
        service: 'api',
        level: 'error',
        message: 'Error executing query',
        error: err.message
      }));
      return res.status(500).json({ error: 'Database query failed' });
    }
    var rows = (result && result.rows ? result.rows : []).map(function(row) {
      return {
        time: row.time,
        request_uuid: uuid.v4()
      };
    });
    res.status(200).json(rows);
  });
});

// catch 404 and forward to error handler
app.use(function(req, res, next) {
  var err = new Error('Not Found');
  err.status = 404;
  next(err);
});

// error handlers
if (app.get('env') === 'development') {
  app.use(function(err, req, res, next) {
    res.status(err.status || 500);
    res.json({
      message: err.message,
      error: err
    });
  });
}

app.use(function(err, req, res, next) {
  res.status(err.status || 500);
  res.json({
    message: err.message,
    error: {}
  });
});

// Allow tests to inject a mock pool
app.setPool = function(customPool) {
  pool = customPool;
};

module.exports = app;
