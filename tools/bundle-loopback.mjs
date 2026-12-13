// Test fixture: bind only IPv4 loopback and serve only public BE4 objects.
// The parent sends an ephemeral server certificate via an anonymous pipe.
import {createServer} from 'node:https';
import {createPrivateKey} from 'node:crypto';
import {createReadStream} from 'node:fs';
import {createInterface} from 'node:readline';
import {join} from 'node:path';

const commands = createInterface({input:process.stdin});
let server;
commands.once('line', line => {
  const {leaf, key} = JSON.parse(line);
  const privateBytes = Buffer.from(key,'base64');
  const tls = {cert:leaf, key:createPrivateKey({key:privateBytes,format:'der',type:'pkcs8'}).export({format:'pem',type:'pkcs8'})};
  privateBytes.fill(0);
  server = createServer(tls, (req,res) => {
    const path = /^\/feed\/(bundle\.txt|[a-f0-9]{64}\.(?:becat|bechunk))$/.exec(req.url);
    if (req.url === '/redirect/bundle.txt') {
      res.writeHead(307, {Location:'/feed/bundle.txt'}).end();
    } else if (path && req.method === 'GET') {
      const stream = createReadStream(join(process.argv[2], path[1]));
      stream.on('error', () => res.writeHead(404).end());
      stream.pipe(res);
    } else res.writeHead(404).end();
  });
  let count = 0;
  server.on('request', () => ++count);
  server.listen(0,'127.0.0.1', () => console.log(server.address().port));
  commands.on('line', cmd => { if (cmd === 'count') console.log(count); });
});
commands.on('close', () => { server?.close(); server?.closeAllConnections(); });
