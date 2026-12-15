// In-process counters, gauges and histograms with Prometheus text exposition (format 0.0.4).
// Memory is bounded: each metric keeps at most `maxSeries` label combinations; further
// combinations are dropped and counted in djl_metrics_series_dropped_total. Use route templates
// and codes as labels, never raw paths, ids or user input.

const NAME = /^[a-zA-Z_:][a-zA-Z0-9_:]*$/;
const LABEL = /^[a-zA-Z_][a-zA-Z0-9_]*$/;
export const DEFAULT_BUCKETS = Object.freeze([0.005, 0.01, 0.025, 0.05, 0.1, 0.25, 0.5, 1, 2.5, 5, 10]);

const escapeHelp = text => String(text).replace(/\\/g, '\\\\').replace(/\n/g, '\\n');
const escapeValue = text => String(text).replace(/\\/g, '\\\\').replace(/\n/g, '\\n').replace(/"/g, '\\"');
const formatNumber = value => Number.isNaN(value) ? 'NaN' : value === Infinity ? '+Inf' : value === -Infinity ? '-Inf' : String(value);

function labelString(names, values, extra = '') {
  const parts = names.map((name, index) => name + '="' + escapeValue(values[index]) + '"');
  if (extra) parts.push(extra);
  return parts.length ? '{' + parts.join(',') + '}' : '';
}

export function createMetrics({ maxSeries = 500 } = {}) {
  const metrics = new Map();
  let dropped = 0;

  function define(type, name, help, labelNames = [], extra = {}) {
    if (!NAME.test(name)) throw new TypeError('Invalid metric name.');
    if (!Array.isArray(labelNames) || labelNames.some(label => !LABEL.test(label) || label === 'le')) throw new TypeError('Invalid label names.');
    if (metrics.has(name)) {
      const existing = metrics.get(name);
      if (existing.type !== type || existing.labelNames.join() !== labelNames.join()) throw new TypeError('Metric redefined differently.');
      return existing.api;
    }
    const metric = { type, name, help, labelNames, series: new Map(), ...extra };
    const seriesFor = (labels = {}) => {
      const values = labelNames.map(label => {
        const value = labels[label];
        return value === undefined || value === null ? '' : String(value).slice(0, 120);
      });
      const key = JSON.stringify(values);
      let series = metric.series.get(key);
      if (!series) {
        if (metric.series.size >= maxSeries) {
          dropped += 1;
          return undefined;
        }
        series = type === 'histogram' ? { values, buckets: metric.buckets.map(() => 0), sum: 0, count: 0 } : { values, value: 0 };
        metric.series.set(key, series);
      }
      return series;
    };
    metric.api = type === 'counter' ? {
      inc(labels, amount = 1) {
        if (!Number.isFinite(amount) || amount < 0) throw new RangeError('Counters only increase.');
        const series = seriesFor(labels);
        if (series) series.value += amount;
      },
    } : type === 'gauge' ? {
      set(labels, value) {
        if (!Number.isFinite(value)) throw new RangeError('Gauge values must be finite.');
        const series = seriesFor(labels);
        if (series) series.value = value;
      },
      inc(labels, amount = 1) {
        if (!Number.isFinite(amount)) throw new RangeError('Gauge changes must be finite.');
        const series = seriesFor(labels);
        if (series) series.value += amount;
      },
      dec(labels, amount = 1) {
        if (!Number.isFinite(amount)) throw new RangeError('Gauge changes must be finite.');
        const series = seriesFor(labels);
        if (series) series.value -= amount;
      },
    } : {
      observe(labels, value) {
        if (!Number.isFinite(value) || value < 0) throw new RangeError('Histogram observations must be finite and non-negative.');
        const series = seriesFor(labels);
        if (!series) return;
        metric.buckets.forEach((bound, index) => { if (value <= bound) series.buckets[index] += 1; });
        series.sum += value;
        series.count += 1;
      },
      /** Start a timer; call the returned function to observe elapsed seconds. */
      startTimer(labels, clock = () => performance.now()) {
        const started = clock();
        return (extraLabels = {}) => metric.api.observe({ ...labels, ...extraLabels }, (clock() - started) / 1000);
      },
    };
    metrics.set(name, metric);
    return metric.api;
  }

  function render() {
    const lines = [];
    for (const metric of metrics.values()) {
      lines.push('# HELP ' + metric.name + ' ' + escapeHelp(metric.help), '# TYPE ' + metric.name + ' ' + metric.type);
      for (const series of metric.series.values()) {
        if (metric.type !== 'histogram') {
          lines.push(metric.name + labelString(metric.labelNames, series.values) + ' ' + formatNumber(series.value));
          continue;
        }
        metric.buckets.forEach((bound, index) => {
          lines.push(metric.name + '_bucket' + labelString(metric.labelNames, series.values, 'le="' + formatNumber(bound) + '"') + ' ' + series.buckets[index]);
        });
        lines.push(metric.name + '_bucket' + labelString(metric.labelNames, series.values, 'le="+Inf"') + ' ' + series.count);
        lines.push(metric.name + '_sum' + labelString(metric.labelNames, series.values) + ' ' + formatNumber(series.sum));
        lines.push(metric.name + '_count' + labelString(metric.labelNames, series.values) + ' ' + series.count);
      }
    }
    lines.push('# HELP djl_metrics_series_dropped_total Label combinations dropped by the series limit.',
      '# TYPE djl_metrics_series_dropped_total counter', 'djl_metrics_series_dropped_total ' + dropped);
    return lines.join('\n') + '\n';
  }

  return {
    counter: (name, help, labelNames) => define('counter', name, help, labelNames),
    gauge: (name, help, labelNames) => define('gauge', name, help, labelNames),
    histogram: (name, help, labelNames, buckets = DEFAULT_BUCKETS) => {
      if (!Array.isArray(buckets) || !buckets.length || buckets.some((bound, index) => !Number.isFinite(bound) || (index && bound <= buckets[index - 1]))) {
        throw new TypeError('Buckets must be finite and strictly increasing.');
      }
      return define('histogram', name, help, labelNames, { buckets: [...buckets] });
    },
    render,
    contentType: 'text/plain; version=0.0.4; charset=utf-8',
  };
}

/** Standard API instruments, created on a registry. */
export function apiInstruments(metrics) {
  return {
    requests: metrics.counter('djl_http_requests_total', 'HTTP requests by route template, method and status class.', ['route', 'method', 'status']),
    duration: metrics.histogram('djl_http_request_duration_seconds', 'HTTP request duration by route template.', ['route', 'method']),
    providerCalls: metrics.counter('djl_provider_calls_total', 'Provider calls by provider, operation and outcome disposition.', ['provider', 'operation', 'outcome']),
    workerTicks: metrics.counter('djl_worker_ticks_total', 'Worker ticks by worker and result.', ['worker', 'result']),
    outboxDepth: metrics.gauge('djl_outbox_depth', 'Pending outbox or reconciliation jobs by queue.', ['queue']),
    operationSignals: metrics.gauge('djl_operation_signal', 'Operational alert signals (1 = raised) by code.', ['code']),
  };
}
