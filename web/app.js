var express = require('express');
var path = require('path');
var logger = require('morgan');
var cookieParser = require('cookie-parser');
var bodyParser = require('body-parser');

var routes = require('./routes/index');

var app = express();

var webMetrics = {
  requestsTotal: 0,
  errorsTotal: 0,
  startedAt: Date.now()
};

// view engine setup
app.set('views', path.join(__dirname, 'views'));
app.set('view engine', 'jade');

// Structured JSON logging to stdout + request metrics
app.use(logger(function(tokens, req, res) {
  var status = Number(tokens.status(req, res));
  webMetrics.requestsTotal += 1;
  if (status >= 500) {
    webMetrics.errorsTotal += 1;
  }
  return JSON.stringify({
    timestamp: new Date().toISOString(),
    service: 'web',
    method: tokens.method(req, res),
    path: tokens.url(req, res),
    status: status,
    response_time_ms: Number(tokens['response-time'](req, res))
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

app.get('/metrics', function(req, res) {
  var uptimeSec = Math.floor((Date.now() - webMetrics.startedAt) / 1000);
  res.set('Content-Type', 'text/plain; version=0.0.4');
  res.status(200).send(
    '# HELP web_http_requests_total Total HTTP requests\n' +
    '# TYPE web_http_requests_total counter\n' +
    'web_http_requests_total ' + webMetrics.requestsTotal + '\n' +
    '# HELP web_http_errors_total Total HTTP 5xx responses\n' +
    '# TYPE web_http_errors_total counter\n' +
    'web_http_errors_total ' + webMetrics.errorsTotal + '\n' +
    '# HELP web_uptime_seconds Process uptime in seconds\n' +
    '# TYPE web_uptime_seconds gauge\n' +
    'web_uptime_seconds ' + uptimeSec + '\n'
  );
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
