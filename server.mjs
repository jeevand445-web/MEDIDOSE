import { createServer } from 'node:http';
import { existsSync } from 'node:fs';
import { readFile } from 'node:fs/promises';
import { loadEnvFile } from 'node:process';
import { fileURLToPath } from 'node:url';
import { randomUUID } from 'node:crypto';
import { extractSamplePrescription } from './demo-prescriptions.mjs';

const localEnv = fileURLToPath(new URL('./.env.local', import.meta.url));
if (existsSync(localEnv)) loadEnvFile(localEnv);

const host = process.env.MEDIDOSE_HOST || '127.0.0.1';
const port = Number(process.env.PORT || 3000);
const publicConfig = {
  supabaseUrl: process.env.MEDIDOSE_SUPABASE_URL || '',
  supabasePublishableKey: process.env.MEDIDOSE_SUPABASE_PUBLISHABLE_KEY || ''
};
if (Boolean(publicConfig.supabaseUrl) !== Boolean(publicConfig.supabasePublishableKey)) {
  throw new Error('Set both Medidose Supabase environment variables.');
}
if (publicConfig.supabasePublishableKey && !publicConfig.supabasePublishableKey.startsWith('sb_publishable_')) {
  throw new Error('MEDIDOSE_SUPABASE_PUBLISHABLE_KEY requires a public sb_publishable_ key.');
}
const aiEndpoint = process.env.MEDIDOSE_AI_ENDPOINT
  ? new URL(process.env.MEDIDOSE_AI_ENDPOINT)
  : null;
if (aiEndpoint && (aiEndpoint.protocol !== 'https:' || aiEndpoint.username || aiEndpoint.password)) {
  throw new Error('MEDIDOSE_AI_ENDPOINT must be an HTTPS URL without credentials.');
}

const publicFiles = new Map([
  ['/assets/index-CiBGGXKm.js', { type: 'text/javascript; charset=utf-8' }],
  ['/assets/index-C6mMkiY4.css', { type: 'text/css; charset=utf-8' }]
]);
for (const [path, file] of publicFiles) {
  file.bytes = await readFile(new URL('.' + path, new URL('./public/', import.meta.url)));
}
const html = await readFile(new URL('./public/index.html', import.meta.url));
const paymentRoles = new Map([
  ['demo_patient_lakshmi', 'patient'],
  ['demo_caregiver_meera', 'caregiver']
]);
const payments = new Map();
const paymentLifetime = 15 * 60 * 1000;

class HttpError extends Error {
  constructor(status, message) {
    super(message);
    this.status = status;
  }
}

function send(request, response, status, type, body) {
  response.writeHead(status, {
    'Content-Type': type,
    'Content-Length': Buffer.byteLength(body),
    'Cache-Control': 'no-store',
    'X-Content-Type-Options': 'nosniff'
  });
  response.end(request.method === 'HEAD' ? undefined : body);
}

function json(request, response, status, payload) {
  send(request, response, status, 'application/json; charset=utf-8', JSON.stringify(payload));
}

async function readJson(request, limit) {
  if (!/^application\/json(?:;|$)/i.test(request.headers['content-type'] || '')) {
    throw new HttpError(415, 'Send a JSON request.');
  }
  if (Number(request.headers['content-length']) > limit) {
    request.resume();
    throw new HttpError(413, 'Request exceeds the size limit.');
  }
  const chunks = [];
  let size = 0;
  for await (const chunk of request.iterator({ destroyOnReturn: false })) {
    size += chunk.length;
    if (size > limit) {
      request.resume();
      throw new HttpError(413, 'Request exceeds the size limit.');
    }
    chunks.push(chunk);
  }
  try {
    const data = JSON.parse(Buffer.concat(chunks).toString('utf8'));
    if (!data || typeof data !== 'object' || Array.isArray(data)) throw new Error();
    return data;
  } catch {
    throw new HttpError(400, 'Send a valid JSON object.');
  }
}

function startPayment(payer, input) {
  if (paymentRoles.get(payer) !== input.role || input.patientId !== 'demo_patient_lakshmi') {
    throw new HttpError(403, 'Use a patient or caregiver demo account for test payment.');
  }
  if (typeof input.orderId !== 'string' || !input.orderId || input.orderId.length > 160 ||
      !Number.isFinite(input.amountInr) || input.amountInr <= 0) {
    throw new HttpError(400, 'A valid test order and positive amount are required.');
  }

  const now = Date.now();
  for (const [id, payment] of payments) {
    if (payment.expiresAt <= now) payments.delete(id);
  }
  if (payments.size >= 1000) throw new HttpError(503, 'The local test gateway is busy.');

  const razorpayOrderId = 'order_test_' + randomUUID();
  const simulatedPaymentId = 'pay_test_' + randomUUID();
  const simulatedSignature = randomUUID();
  payments.set(razorpayOrderId, {
    payer, orderId: input.orderId, simulatedPaymentId, simulatedSignature,
    expiresAt: now + paymentLifetime
  });
  return { razorpayOrderId, simulatedPaymentId, simulatedSignature };
}

function verifyPayment(payer, input) {
  const payment = payments.get(input.razorpayOrderId);
  if (!payment || payment.expiresAt <= Date.now() || payment.payer !== payer ||
      payment.orderId !== input.orderId || payment.simulatedPaymentId !== input.razorpayPaymentId ||
      payment.simulatedSignature !== input.razorpaySignature) {
    throw new HttpError(400, 'The test payment could not be verified.');
  }
  payment.verifiedAt ??= new Date().toISOString();
  return { verified: true, gatewayRef: payment.simulatedPaymentId, verifiedAt: payment.verifiedAt };
}

async function analyzePrescription(authorization, payer, input) {
  if (payer === 'demo_pharmacist_rao') {
    const extraction = typeof input.fileBase64 === 'string' && extractSamplePrescription(input.fileBase64);
    if (extraction) return { extraction };
    throw new HttpError(422, 'Local demo pre-fill supports the built-in sample prescriptions. Use manual entry for other files.');
  }

  if (!/^Bearer [^\s]+$/i.test(authorization) || payer) {
    throw new HttpError(403, 'Sign in as a pharmacist to analyze a prescription.');
  }
  if (!aiEndpoint || !publicConfig.supabaseUrl) {
    throw new HttpError(503, 'Connected prescription analysis requires a configured backend.');
  }

  const upstream = await fetch(aiEndpoint, {
    method: 'POST',
    headers: { authorization, 'content-type': 'application/json' },
    redirect: 'error',
    signal: AbortSignal.timeout(60000),
    body: JSON.stringify(input)
  });
  if (!upstream.ok) throw new HttpError(upstream.status, 'The configured prescription analysis service could not complete the request.');
  const result = await upstream.json();
  if (!Array.isArray(result.extraction?.medicines)) {
    throw new HttpError(502, 'The prescription analysis service returned an unexpected response.');
  }
  return result;
}

async function handleApi(request, response, path) {
  if (!['/api/payments/razorpay-order', '/api/payments/razorpay-verify', '/api/prescriptions/ai-analyze'].includes(path)) {
    throw new HttpError(404, 'Endpoint not found.');
  }
  if (request.method !== 'POST') throw new HttpError(405, 'Use POST for this endpoint.');
  const authorization = request.headers.authorization || '';
  const payer = authorization.match(/^Bearer demo-sandbox:([a-z_]+)$/i)?.[1];
  if (path === '/api/prescriptions/ai-analyze') {
    const input = await readJson(request, 14 * 1024 * 1024);
    return json(request, response, 200, await analyzePrescription(authorization, payer, input));
  }
  if (!paymentRoles.has(payer)) throw new HttpError(403, 'Open a demo account to use test payments.');
  const input = await readJson(request, 8192);
  const result = path.endsWith('-order') ? startPayment(payer, input) : verifyPayment(payer, input);
  return json(request, response, 200, result);
}

createServer(async (request, response) => {
  try {
    const path = new URL(request.url, 'http://localhost').pathname;
    if (path.startsWith('/api/')) return await handleApi(request, response, path);
    if (!['GET', 'HEAD'].includes(request.method)) throw new HttpError(405, 'Method not allowed.');
    if (path === '/config.js') {
      return send(request, response, 200, 'text/javascript; charset=utf-8',
        'globalThis.MEDIDOSE_CONFIG = ' + JSON.stringify(publicConfig) + ';\n');
    }
    const asset = publicFiles.get(path);
    if (asset) return send(request, response, 200, asset.type, asset.bytes);
    if (path.startsWith('/assets/') || /\.[a-z0-9]+$/i.test(path)) {
      throw new HttpError(404, 'File not found.');
    }
    return send(request, response, 200, 'text/html; charset=utf-8', html);
  } catch (error) {
    const status = error instanceof HttpError ? error.status : 500;
    if (status === 500) console.error(error.name, error.message);
    return json(request, response, status, {
      error: status === 500 ? 'The local server could not complete this request.' : error.message
    });
  }
}).listen(port, host, () => console.log('Medidose is running at http://' + host + ':' + port));
