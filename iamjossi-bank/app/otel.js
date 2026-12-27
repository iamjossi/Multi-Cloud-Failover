const { NodeSDK } = require('@opentelemetry/sdk-node');
const { getNodeAutoInstrumentations } = require('@opentelemetry/auto-instrumentations-node');
const { OTLPTraceExporter } = require('@opentelemetry/exporter-trace-otlp-http');
const { OTLPMetricExporter } = require('@opentelemetry/exporter-metrics-otlp-http');
const { OTLPLogExporter } = require('@opentelemetry/exporter-logs-otlp-http');
const { PeriodicExportingMetricReader } = require('@opentelemetry/sdk-metrics');
const { BatchLogRecordProcessor } = require('@opentelemetry/sdk-logs');
const { logs, SeverityNumber } = require('@opentelemetry/api');
const { resourceFromAttributes } = require('@opentelemetry/resources');

const endpoint = (process.env.GRAFANA_OTLP_ENDPOINT || '').replace(/\/$/, '');
const token = process.env.GRAFANA_OTLP_TOKEN || '';
const instanceId = process.env.GRAFANA_INSTANCE_ID || '';
const cloud = (process.env.PRIMARY_CLOUD || 'local').toLowerCase();

if (endpoint && token && instanceId) {
  const headers = { Authorization: 'Basic ' + Buffer.from(`${instanceId}:${token}`).toString('base64') };
  const sdk = new NodeSDK({
    resource: resourceFromAttributes({
      'service.name': 'iamjossi-bank',
      'service.version': '1.0.0',
      'cloud.provider': cloud,
      'deployment.environment': process.env.ENVIRONMENT || 'dev'
    }),
    traceExporter: new OTLPTraceExporter({ url: `${endpoint}/v1/traces`, headers }),
    metricReaders: [new PeriodicExportingMetricReader({
      exporter: new OTLPMetricExporter({ url: `${endpoint}/v1/metrics`, headers }),
      exportIntervalMillis: 15000
    })],
    logRecordProcessors: [new BatchLogRecordProcessor({
      exporter: new OTLPLogExporter({ url: `${endpoint}/v1/logs`, headers })
    })],
    instrumentations: [getNodeAutoInstrumentations({
      '@opentelemetry/instrumentation-fs': { enabled: false }
    })]
  });
  sdk.start();
  const otelLogger = logs.getLogger('iamjossi-bank');
  for (const [method, severity] of [['log', SeverityNumber.INFO], ['error', SeverityNumber.ERROR], ['warn', SeverityNumber.WARN]]) {
    const original = console[method].bind(console);
    console[method] = (...args) => {
      original(...args);
      otelLogger.emit({ severityNumber: severity, body: args.map(String).join(' ') });
    };
  }
  console.log('OpenTelemetry exporting traces metrics logs to Grafana Cloud, cloud=' + cloud);
  process.on('SIGTERM', () => sdk.shutdown().finally(() => process.exit(0)));
} else {
  console.log('OpenTelemetry disabled: missing Grafana endpoint, token, or instance ID');
}
