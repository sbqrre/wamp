import assert from 'node:assert/strict'
import { spawn } from 'node:child_process'
import { once } from 'node:events'
import { fileURLToPath } from 'node:url'
import test from 'node:test'
import { WebSocketServer } from 'ws'

const abort = '[3,{},"wamp.error.protocol_violation"]'
const entry = fileURLToPath(new URL('./client.mjs', import.meta.url))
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
