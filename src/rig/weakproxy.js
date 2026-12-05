// 弱网代理：按 SNI 透传 TLS，不终止加密；对每条连接施加延迟、抖动、带宽上限、周期性断流
const net = require('net');
const dns = require('dns');
const fs = require('fs');
const path = require('path');

const CFG = {
  port: Number(process.env.WEAK_PORT || 443),
  delayMs: Number(process.env.WEAK_DELAY || 120),
  jitterMs: Number(process.env.WEAK_JITTER || 40),
  rateBps: Number(process.env.WEAK_RATE || 65536),
  stallEveryMs: Number(process.env.WEAK_STALL_EVERY || 8000),
  stallForMs: Number(process.env.WEAK_STALL_FOR || 1200),
};
const RESOLVERS = (process.env.WEAK_DNS || '223.5.5.5,192.168.1.1').split(',');
const resolver = new dns.Resolver();
resolver.setServers(RESOLVERS);
const dnsCache = new Map();
function resolveHost(name, cb) {
  const hit = dnsCache.get(name);
  if (hit && Date.now() < hit.exp) return cb(null, hit.addrs);
  resolver.resolve4(name, (err, addrs) => {
    if (!err && addrs && addrs.length) dnsCache.set(name, { addrs, exp: Date.now() + 300000 });
    cb(err, addrs);
  });
}
const LOG = path.join(__dirname, 'weakproxy.log');
const log = (s) => { try { fs.appendFileSync(LOG, `[${new Date().toISOString()}] ${s}\n`); } catch (e) {} };

let blockedUntil = 0;
if (CFG.stallEveryMs > 0) {
  setInterval(() => { blockedUntil = Date.now() + CFG.stallForMs; }, CFG.stallEveryMs);
}

function parseSNI(buf) {
  try {
    if (buf.length < 6 || buf[0] !== 0x16) return null;
    let p = 5;
    if (buf[p] !== 0x01) return null;
    p += 4 + 2 + 32;
    const sidLen = buf[p]; p += 1 + sidLen;
    const csLen = buf.readUInt16BE(p); p += 2 + csLen;
    const cmLen = buf[p]; p += 1 + cmLen;
    const extLen = buf.readUInt16BE(p); p += 2;
    const end = Math.min(p + extLen, buf.length);
    while (p + 4 <= end) {
      const type = buf.readUInt16BE(p);
      const len = buf.readUInt16BE(p + 2);
      p += 4;
      if (p + len > end) break;
      if (type === 0) {
        let q = p + 2;
        while (q + 3 <= p + len) {
          const ntype = buf[q];
          const nlen = buf.readUInt16BE(q + 1);
          if (ntype === 0) return buf.slice(q + 3, q + 3 + nlen).toString();
          q += 3 + nlen;
        }
      }
      p += len;
    }
  } catch (e) {}
  return null;
}

function pump(src, dst, stats, dir) {
  let credit = CFG.rateBps * 0.2;
  let last = Date.now();
  src.on('data', (chunk) => {
    src.pause();
    let off = 0;
    const step = () => {
      if (off >= chunk.length) { src.resume(); return; }
      const now = Date.now();
      credit = Math.min(credit + CFG.rateBps * (now - last) / 1000, CFG.rateBps * 0.5);
      last = now;
      if (now < blockedUntil) { setTimeout(step, 30); return; }
      if (credit <= 0) { setTimeout(step, 15); return; }
      const n = Math.min(chunk.length - off, Math.max(1, Math.floor(credit)));
      credit -= n;
      if (dir === 'up') stats.up += n; else stats.down += n;
      const part = chunk.slice(off, off + n);
      off += n;
      setTimeout(() => {
        if (!dst.destroyed) dst.write(part);
        step();
      }, CFG.delayMs + Math.random() * CFG.jitterMs);
    };
    step();
  });
}

const server = net.createServer((c) => {
  const t0 = Date.now();
  const stats = { up: 0, down: 0 };
  c.setNoDelay(true);
  let buf = Buffer.alloc(0);
  let routed = false;
  const onData = (d) => {
    buf = Buffer.concat([buf, d]);
    const name = parseSNI(buf);
    if (!name) {
      if (buf.length > 8192) { log('drop_no_sni'); c.destroy(); }
      return;
    }
    routed = true;
    c.removeListener('data', onData);
    c.pause();
    resolveHost(name, (err, addrs) => {
      if (err || !addrs || !addrs.length) { log(`dns_fail ${name} ${err && err.code}`); c.destroy(); return; }
      const up = net.connect({ host: addrs[0], port: 443 }, () => {
        up.setNoDelay(true);
        up.write(buf);
        stats.up += buf.length;
        c.resume();
        pump(c, up, stats, 'up');
        pump(up, c, stats, 'down');
      });
      up.on('error', () => c.destroy());
      c.on('error', () => {});
      up.on('close', () => {
        log(`close ${name} up=${stats.up} down=${stats.down} ms=${Date.now() - t0}`);
        c.end();
      });
      c.on('close', () => up.end());
    });
  };
  c.on('data', onData);
  c.on('error', () => {});
});

process.on('uncaughtException', (e) => log(`uncaught ${e.message}`));
server.listen(CFG.port, '127.0.0.1', () => {
  log(`listen ${CFG.port} delay=${CFG.delayMs} rate=${CFG.rateBps} stall=${CFG.stallEveryMs}/${CFG.stallForMs}`);
  console.log(`weakproxy listening 127.0.0.1:${CFG.port} delay=${CFG.delayMs}ms rate=${CFG.rateBps}B/s`);
});
