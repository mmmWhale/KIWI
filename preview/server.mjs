import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const PORT = Number(process.env.PORT || 3456);

const MIME_TYPES = {
  '.html': 'text/html; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.js': 'application/javascript; charset=utf-8',
  '.mjs': 'application/javascript; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.svg': 'image/svg+xml',
  '.png': 'image/png',
  '.jpg': 'image/jpeg',
  '.ico': 'image/x-icon'
};

const server = http.createServer(async (req, res) => {
  try {
    const reqUrl = new URL(req.url || '/', `http://${req.headers.host || 'localhost'}`);

    // Optional CORS-free local proxy for checking real AI provider API balances
    if (reqUrl.pathname === '/api/check-balance' && req.method === 'POST') {
      let body = '';
      for await (const chunk of req) body += chunk;
      const { provider, apiKey, endpoint } = JSON.parse(body || '{}');

      let targetUrl = endpoint;
      if (provider === 'deepseek') targetUrl = 'https://api.deepseek.com/user/balance';
      else if (provider === 'openrouter') targetUrl = 'https://openrouter.ai/api/v1/credits';
      else if (provider === 'openai') targetUrl = 'https://api.openai.com/dashboard/billing/credit_grants';

      if (!targetUrl || !apiKey) {
        res.writeHead(400, { 'Content-Type': 'application/json; charset=utf-8' });
        res.end(JSON.stringify({ ok: false, error: 'Missing targetUrl or apiKey' }));
        return;
      }

      const upstream = await fetch(targetUrl, {
        headers: { Authorization: `Bearer ${apiKey}` }
      });
      const json = await upstream.json();
      res.writeHead(upstream.status, { 'Content-Type': 'application/json; charset=utf-8' });
      res.end(JSON.stringify({ ok: upstream.ok, raw: json }));
      return;
    }

    let safePath = path.normalize(decodeURIComponent(reqUrl.pathname)).replace(/^(\.\.[/\\])+/, '');
    if (safePath === '/' || safePath === '\\') safePath = '/index.html';

    const filePath = path.join(__dirname, safePath);
    if (!filePath.startsWith(__dirname) || !fs.existsSync(filePath) || fs.statSync(filePath).isDirectory()) {
      res.writeHead(404, { 'Content-Type': 'text/plain; charset=utf-8' });
      res.end('Not Found');
      return;
    }

    const ext = path.extname(filePath).toLowerCase();
    res.writeHead(200, {
      'Content-Type': MIME_TYPES[ext] || 'application/octet-stream',
      'Cache-Control': 'no-cache'
    });
    fs.createReadStream(filePath).pipe(res);
  } catch (err) {
    res.writeHead(500, { 'Content-Type': 'application/json; charset=utf-8' });
    res.end(JSON.stringify({ ok: false, error: String(err.message || err) }));
  }
});

server.listen(PORT, '127.0.0.1', () => {
  console.log(`DuoMatrix Interactive Simulator running at http://127.0.0.1:${PORT}`);
});
