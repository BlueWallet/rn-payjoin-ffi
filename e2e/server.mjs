// Host side of the e2e test: an OHTTP relay for the app to talk through, and a
// sink the app reports its result to.
//
// The relay in payjoin-mailroom refuses gateways on loopback addresses, so this
// one stands in for it. A relay only forwards opaque bodies; everything that is
// payjoin stays in the app and in the directory.
//
//   node e2e/server.mjs [timeoutSeconds]    exits 0 on PASS, 1 on FAIL or timeout
import http from 'node:http';

const PORT = 18088;
const timeout = Number(process.argv[2] ?? 300) * 1000;

const body = async req => {
  const chunks = [];
  for await (const chunk of req) chunks.push(chunk);
  return Buffer.concat(chunks);
};

http
  .createServer(async (req, res) => {
    const data = await body(req);
    if (req.url === '/result') {
      res.end();
      const result = JSON.parse(data);
      console.log(JSON.stringify(result, null, 2));
      process.exit(result.ok ? 0 : 1);
    }
    // POST /<gateway origin>: forward to that gateway and hand its answer back.
    try {
      const gateway = await fetch(new URL('/.well-known/ohttp-gateway', req.url.slice(1)), {
        method: 'POST',
        headers: { 'content-type': 'message/ohttp-req' },
        body: data,
      });
      res.writeHead(gateway.status, { 'content-type': 'message/ohttp-res' });
      res.end(Buffer.from(await gateway.arrayBuffer()));
    } catch (e) {
      res.writeHead(502);
      res.end(String(e));
    }
  })
  .listen(PORT, '127.0.0.1', () => console.log(`relay and result sink on 127.0.0.1:${PORT}`));

setTimeout(() => {
  console.error('no result from the app');
  process.exit(1);
}, timeout);
