const http = require('http');
http.createServer((req, res) => {
  res.writeHead(200, { 'Content-Type': 'text/plain' });
  res.end('WEAKRIG-OK\n');
}).listen(18080, '0.0.0.0', () => console.log('listening 18080'));
