import { randomBytes } from 'node:crypto'
import { once } from 'node:events'
import { WebSocketServer, WebSocket } from 'ws'
import * as core from '../_build/js/release/build/examples/bridge/bridge.js'

export const protocol = 'wamp.2.json'

export async function serve(port) {
  const router = core.router(() => randomBytes(8).readBigUInt64BE())
  const sockets = new Map()
  const server = new WebSocketServer({
    host: '127.0.0.1', port, maxPayload: 1024 * 1024,
    verifyClient: ({ req }) => (req.headers['sec-websocket-protocol'] ?? '')
      .split(',').some(token => token.trim() === protocol),
    handleProtocols: offered => offered.has(protocol) && protocol
  })
  let next = 0
  const send = (id, text) => {
    const ws = sockets.get(id)
    if (ws?.readyState === WebSocket.OPEN) ws.send(text)
  }
  const close = id => sockets.get(id)?.close(1000)
  server.on('connection', ws => {
    const id = ++next
    sockets.set(id, ws)
    core.attach(router, id)
    ws.on('message', (data, binary) => {
      // The JSON subprotocol is text only. An empty frame triggers ABORT.
      core.dispatch(router, id, binary ? '' : data.toString(), send, close)
    })
    ws.on('error', () => ws.terminate())
    ws.on('close', () => {
      sockets.delete(id)
      core.detach(router, id, send, close)
    })
  })
  await once(server, 'listening')
  return server
}

if (import.meta.main) {
  const server = await serve(Number(process.env.PORT ?? 8080))
  console.log('Listening on ws://127.0.0.1:' + server.address().port)
}
