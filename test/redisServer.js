/* eslint-env mocha */
// The specs need a Redis on localhost:6379. Start one in memory unless one is already listening (e.g. a local Redis).
const net = require("net");
const { RedisMemoryServer } = require("redis-memory-server");

const PORT = 6379;
let server;

const isListening = () => new Promise(resolve => {
  const socket = net.connect(PORT, "localhost");
  socket.once("connect", () => { socket.end(); resolve(true); });
  socket.once("error", () => resolve(false));
});

before(function () {
  this.timeout(300000);
  return isListening().then(listening => {
    if (listening) return;
    server = new RedisMemoryServer({ instance: { port: PORT } });
    return server.start();
  });
});

after(() => server && server.stop());
