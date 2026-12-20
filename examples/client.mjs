import { WebSocket } from 'ws'
import { protocol, serve } from './server.mjs'
import * as core from '../_build/js/release/build/examples/bridge/bridge.js'

const local = process.argv.includes('--local') ? await serve(0) : null
const url = 'ws://127.0.0.1:' + (local?.address().port ?? process.env.PORT ?? 8080)
const active = new Set()
const seen = new Set()
const timer = setTimeout(() => { throw new Error('Demo timeout') }, 8000)

function connect(service) {
  const ws = new WebSocket(url, protocol)
  const client = core.client()
  active.add(ws)
  const send = frame => ws.send(frame)
  let done = false
  ws.on('open', () => {
    if (ws.protocol !== protocol) throw new Error('Subprotocol mismatch')
    send(core.join(client))
  })
  ws.on('message', (data, binary) => {
    if (binary) throw new Error('Expected a JSON text message')
    const status = core.advance(client, data.toString(), service, send)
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
      default: throw new Error(status + ' ' + data)
    }
  })
  ws.on('close', () => {
    if (!done) throw new Error('Connection closed before GOODBYE')
    active.delete(ws)
    if (active.size === 0) {
      clearTimeout(timer)
      local?.close()
      if (seen.size !== 2) throw new Error('Missing EVENT or RESULT')
      console.log('GOODBYE x 2')
    }
  })
  return () => send(core.leave(client))
}

const finishService = connect(true)
