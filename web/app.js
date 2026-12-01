var express = require('express');
var path = require('path');
var logger = require('morgan');
var cookieParser = require('cookie-parser');
var bodyParser = require('body-parser');
var promClient = require('prom-client');

var routes = require('./routes/index');

var app = express();

var register = new promClient.Registry();
promClient.collectDefaultMetrics({ register: register });

var startedAt = Date.now();
var webRequestsTotal = new promClient.Counter({
  name: 'web_http_requests_total',
  help: 'Total HTTP requests',
  registers: [register]
});
var webErrorsTotal = new promClient.Counter({
  name: 'web_http_errors_total',
  help: 'Total HTTP 5xx responses',
  registers: [register]
});
var webRequestDuration = new promClient.Histogram({
  name: 'web_http_request_duration_seconds',
  help: 'HTTP request duration in seconds',
  labelNames: ['method', 'status'],
  buckets: [0.005, 0.01, 0.025, 0.05, 0.1, 0.25, 0.5, 1, 2.5, 5],
  registers: [register]
});
var webUptimeSeconds = new promClient.Gauge({
  name: 'web_uptime_seconds',
  help: 'Process uptime in seconds',
  registers: [register]
});

// view engine setup
app.set('views', path.join(__dirname, 'views'));
app.set('view engine', 'jade');

// Structured JSON logging to stdout + request metrics
app.use(logger(function(tokens, req, res) {
  var status = Number(tokens.status(req, res));
  var responseTimeMs = Number(tokens['response-time'](req, res)) || 0;
  webRequestsTotal.inc();
  if (status >= 500) {
    webErrorsTotal.inc();
  }
  webRequestDuration.observe(
    { method: tokens.method(req, res), status: String(status) },
    responseTimeMs / 1000
  );
  return JSON.stringify({
    timestamp: new Date().toISOString(),
    service: 'web',
    method: tokens.method(req, res),
    path: tokens.url(req, res),
    status: status,
    response_time_ms: responseTimeMs
  });
}));

app.use(bodyParser.json());
app.use(bodyParser.urlencoded({ extended: false }));
app.use(cookieParser());
app.use(express.static(path.join(__dirname, 'public')));

// Health & readiness probes for Kubernetes/ALB
app.get('/healthz', function(req, res) {
  res.status(200).json({ status: 'ok', service: 'web' });
});

app.get('/readyz', function(req, res) {
  res.status(200).json({ status: 'ready', service: 'web' });
});

app.get('/metrics', async function(req, res) {
  webUptimeSeconds.set(Math.floor((Date.now() - startedAt) / 1000));
  res.set('Content-Type', register.contentType);
  res.status(200).send(await register.metrics());
});

app.use('/', routes);

// catch 404 and forward to error handler
app.use(function(req, res, next) {
  var err = new Error('Not Found');
  err.status = 404;
  next(err);
});

// development error handler
if (app.get('env') === 'development') {
  app.use(function(err, req, res, next) {
    res.status(err.status || 500);
    res.render('error', {
      message: err.message,
      error: err
    });
  });
}

// production error handler
app.use(function(err, req, res, next) {
  res.status(err.status || 500);
  res.render('error', {
    message: err.message,
    error: {}
  });
});

module.exports = app;
