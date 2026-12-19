// Starts this folder's bin/serve.js on a free port, as a separate process.
import { spawn } from 'node:child_process';
import net from 'node:net';
import { fileURLToPath } from 'node:url';

export async function freePort() {
  const s = net.createServer();
  await new Promise((done) => s.listen(0, done));
  const { port } = s.address();
  await new Promise((done) => s.close(done));
  return port;
}

/** Resolves to { url, stop } once the server prints its "listening on" line. */
export async function startServer(args = []) {
  const port = await freePort();
  const serve = fileURLToPath(new URL('../bin/serve.js', import.meta.url));
  const child = spawn(process.execPath, [serve, '--port', String(port), ...args], {
    env: { ...process.env, QUIET: '1' },
    stdio: ['ignore', 'pipe', 'inherit'],
  });
  await new Promise((resolve, reject) => {
    child.once('exit', (code) => reject(new Error(`server exited (${code})`)));
    child.stdout.on('data', (d) => {
      if (String(d).includes('listening on')) resolve();
    });
  });
  return {
    url: `http://localhost:${port}`,
    stop: () => child.kill(),
  };
}
