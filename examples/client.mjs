import { WebSocket } from 'ws'
import { protocol, serve } from './server.mjs'
import * as core from '../_build/js/release/build/examples/bridge/bridge.js'

const local = process.argv.includes('--local') ? await serve(0) : null
const url = 'ws://127.0.0.1:' + (local?.address().port ?? process.env.PORT ?? 8080)
const active = new Set()
const seen = new Set()
let failed = false
const timer = setTimeout(() => fail('Demo timeout'), 8000)

// WebSocket.close queues a close frame after pending sends, including ABORT.
function fail(reason) {
  if (failed) return
  failed = true
  process.exitCode = 1
  console.error(reason)
  clearTimeout(timer)
  local?.close()
  for (const socket of active) {
    socket.close()
    setTimeout(() => socket.terminate(), 1500).unref()
  }
}

function connect(service) {
  const ws = new WebSocket(url, protocol)
  const client = core.client()
  active.add(ws)
  const send = frame => ws.send(frame)
  let done = false
  ws.on('error', error => fail(error.message))
  ws.on('open', () => {
    if (ws.protocol !== protocol) return fail('Subprotocol mismatch')
    send(core.join(client))
  })
  ws.on('message', (data, binary) => {
    if (failed) return
    const status = core.advance(client, binary ? '' : data.toString(), service, send)
    switch (status) {
      case 'continue': break
      case 'ready': connect(false); break
      case 'event':
      case 'result':
        console.log(service ? 'EVENT 你好' : 'RESULT answer=42')
        seen.add(status)
        break
      case 'done':
        done = true
        if (!service) finishService()
        break
      default: fail(status)
    }
  })
  ws.on('close', () => {
    active.delete(ws)
    if (failed) return
    if (!done) return fail('Connection closed before GOODBYE')
    if (active.size === 0) {
      clearTimeout(timer)
      local?.close()
      if (seen.size !== 2) return fail('Missing EVENT or RESULT')
      console.log('GOODBYE x 2')
    }
  })
  return () => send(core.leave(client))
}

const finishService = connect(true)
