require('./otel');
const express = require('express');
const helmet = require('helmet');
const { rateLimit } = require('express-rate-limit');
const path = require('path');
const { MongoClient } = require('mongodb');

const app = express();
const PORT = process.env.PORT || 8080;
const DEMO = process.env.DEMO_MODE === 'true';
app.use(helmet({ contentSecurityPolicy: false }));
app.use(express.json());
app.use('/api', rateLimit({ windowMs: 15 * 60 * 1000, max: 100, standardHeaders: true, legacyHeaders: false }));
app.use('/api/transact', rateLimit({ windowMs: 15 * 60 * 1000, max: 20, standardHeaders: true, legacyHeaders: false }));
app.use(express.static(path.join(__dirname, 'public')));
// request-logger
app.use((req, res, next) => {
  const start = Date.now();
  res.on('finish', () => console.log(`${req.method} ${req.path} ${res.statusCode} ${Date.now() - start}ms cloud=${process.env.PRIMARY_CLOUD || 'LOCAL'}`));
  next();
});

let db = null;
let demoAccount = { name: 'Jossi', balance: 1250000, accountNumber: '0123456789', currency: 'NGN' };
let demoKeys = new Map();
let demoTx = [
  { type: 'Credit', label: 'Salary', amount: 850000, date: new Date().toISOString() },
  { type: 'Debit', label: 'Mobile top-up', amount: -5000, date: new Date().toISOString() }
];

async function connectDb() {
  if (DEMO || !process.env.MONGODB_URI) return;
  const client = new MongoClient(process.env.MONGODB_URI);
  await client.connect();
  db = client.db('iamjossi_bank');
  await db.collection('idempotency').createIndex({ sub: 1, key: 1 }, { unique: true });
  console.log('Connected to Atlas');
}

let auth = (req, res, next) => next();
if (!DEMO) {
  const { auth: jwtAuth } = require('express-oauth2-jwt-bearer');
  auth = jwtAuth({
    audience: process.env.AUTH0_AUDIENCE,
    issuerBaseURL: `https://${process.env.AUTH0_DOMAIN}/`
  });
}

app.get('/api/config', (req, res) => res.json({
  demo: DEMO,
  domain: process.env.AUTH0_DOMAIN || null,
  clientId: process.env.AUTH0_SPA_CLIENT_ID || null,
  audience: process.env.AUTH0_AUDIENCE || null
}));

app.get('/health', (req, res) => res.json({ status: 'ok', cloud: process.env.PRIMARY_CLOUD || 'local' }));

app.get('/api/me', auth, async (req, res) => {
  if (DEMO) return res.json({ ...demoAccount, transactions: demoTx });
  const sub = req.auth.payload.sub;
  let account = await db.collection('accounts').findOne({ sub });
  if (!account) {
    account = { sub, balance: 100000, accountNumber: String(Math.floor(1000000000 + Math.random() * 9000000000)), currency: 'NGN', createdAt: new Date() };
    await db.collection('accounts').insertOne(account);
  }
  const transactions = await db.collection('transactions').find({ sub }).sort({ date: -1 }).limit(20).toArray();
  res.json({ balance: account.balance, accountNumber: account.accountNumber, currency: account.currency, transactions });
});

app.post('/api/transact', auth, async (req, res) => {
  const { label, amount } = req.body;
  const idemKey = req.get('Idempotency-Key');
  const value = Math.abs(Number(amount));
  if (!label || !value) return res.status(400).json({ error: 'label and amount required' });
  if (DEMO) {
    if (idemKey && demoKeys.has(idemKey)) return res.json(demoKeys.get(idemKey));
    if (value > demoAccount.balance) return res.status(400).json({ error: 'Insufficient balance' });
    demoAccount.balance -= value;
    const tx = { type: 'Debit', label, amount: -value, date: new Date().toISOString() };
    demoTx.unshift(tx);
    const demoResult = { balance: demoAccount.balance, transaction: tx };
    if (idemKey) demoKeys.set(idemKey, demoResult);
    return res.json(demoResult);
  }
  const sub = req.auth.payload.sub;
  if (idemKey) {
    const prior = await db.collection('idempotency').findOne({ sub, key: idemKey });
    if (prior) return res.json(prior.result);
  }
  const result = await db.collection('accounts').findOneAndUpdate(
    { sub, balance: { $gte: value } },
    { $inc: { balance: -value } },
    { returnDocument: 'after' }
  );
  if (!result) return res.status(400).json({ error: 'Insufficient balance' });
  const tx = { sub, type: 'Debit', label, amount: -value, date: new Date() };
  await db.collection('transactions').insertOne(tx);
  const finalResult = { balance: result.balance, transaction: tx };
  if (idemKey) {
    try { await db.collection('idempotency').insertOne({ sub, key: idemKey, result: finalResult, createdAt: new Date() }); }
    catch (e) { if (e.code !== 11000) throw e; }
  }
  res.json(finalResult);
});

app.listen(PORT, () => console.log(`iamjossi bank on ${PORT}, demo=${DEMO}`));
connectDb().catch(err => console.error('Atlas connection failed:', err.message));
