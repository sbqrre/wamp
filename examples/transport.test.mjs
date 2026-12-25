import assert from 'node:assert/strict'
import { spawn } from 'node:child_process'
import { once } from 'node:events'
import { fileURLToPath } from 'node:url'
import test from 'node:test'
import { WebSocket, WebSocketServer } from 'ws'
import { serve } from './server.mjs'

const abort = '[3,{},"wamp.error.protocol_violation"]'
const entry = fileURLToPath(new URL('./client.mjs', import.meta.url))

async function connectToRouter(t, protocols) {
  const server = await serve(0)
  const ws = new WebSocket('ws://127.0.0.1:' + server.address().port, protocols)
  t.after(async () => {
    ws.terminate()
    for (const peer of server.clients) peer.terminate()
    await new Promise(resolve => server.close(resolve))
  })
  return ws
}

for (const [name, offered] of [
  ['missing subprotocol', []],
  ['unsupported subprotocol', ['wamp.2.msgpack']]
]) {
  test('router refuses ' + name, { timeout: 8000 }, async t => {
    const ws = await connectToRouter(t, offered)
    await assert.rejects(once(ws, 'open'), /Unexpected server response: 401/)
  })
}

const hello = '[1,"lab",{"roles":{"caller":{}}}]'
for (const [name, frame, replies] of [
  ['binary message', Buffer.from('[48,1,{},"app.echo"]'), [abort]],
  ['duplicate HELLO', hello, [abort]],
  ['peer ABORT', abort, []],
  ['peer GOODBYE', '[6,{},"wamp.close.normal"]', ['[6,{},"wamp.close.goodbye_and_out"]']]
]) {
  test('router closes after ' + name, { timeout: 8000 }, async t => {
    const ws = await connectToRouter(t, ['wamp.2.msgpack', 'wamp.2.json'])
    await once(ws, 'open')
    assert.equal(ws.protocol, 'wamp.2.json')
    ws.send(hello)
    const [welcome, binary] = await once(ws, 'message')
    assert.equal(binary, false)
    assert.equal(JSON.parse(welcome)[0], 2)
    // Record all frames before close, including any unexpected second reply.
    const received = []
    ws.on('message', (data, isBinary) => received.push(isBinary ? data : data.toString()))
    ws.send(frame)
    const [code] = await once(ws, 'close')
    assert.equal(code, 1000)
    assert.deepEqual(received, replies)
  })
}

for (const [name, frame, replies] of [
  ['binary frame', Buffer.from('[]'), [abort]],
  ['invalid text frame', '[]', [abort]],
  ['remote ABORT', '[3,{},"wamp.error.no_such_realm"]', []]
]) {
  test(name, { timeout: 8000 }, async t => {
    const server = new WebSocketServer({ host: '127.0.0.1', port: 0 })
    await once(server, 'listening')
    const received = []
    const closed = new Promise(resolve => {
      server.on('connection', ws => {
        ws.on('message', data => {
          received.push(data.toString())
          if (received.length === 1) ws.send(frame)
        })
        ws.on('close', resolve)
      })
    })
    const child = spawn(process.execPath, [entry], {
      env: { ...process.env, PORT: String(server.address().port) }
    })
    t.after(() => {
      if (child.exitCode === null) child.kill()
      for (const ws of server.clients) ws.terminate()
      server.close()
    })
    const [[exitCode], closeCode] = await Promise.all([once(child, 'exit'), closed])
    assert.equal(exitCode, 1)
    assert.equal(JSON.parse(received[0])[0], 1)
    assert.deepEqual(received.slice(1), replies)
    assert.notEqual(closeCode, 1006)
  })
}
