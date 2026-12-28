'use strict'
// Config ---------------------------------------------------------------------
const http = require('node:http')
const crypto = require('node:crypto')
const fs = require('node:fs')
const path = require('node:path')

const port = 18473
const host = '127.0.0.1'
const queue = path.join(__dirname, '.local-queue')
const actions = new Set(['status','look','forward','back','up','down','left','right'])
const [operation, argument] = process.argv.slice(2)

// Functions / local file queue. The WebSocket never accepts control requests.
// Each job expires in three seconds. A lost response never repeats a movement.
async function request() {
  const id = crypto.randomUUID()
  const job = path.join(queue,id)
  fs.writeFileSync(job+'.tmp',JSON.stringify({operation,argument,expires:Date.now()+3000}))
  fs.renameSync(job+'.tmp',job+'.job')
  for(let i=0;i<130;i++) {
    await new Promise(resolve=>setTimeout(resolve,100))
    if(fs.existsSync(job+'.reply')) {
      const response=JSON.parse(fs.readFileSync(job+'.reply','utf8'))
      fs.unlinkSync(job+'.reply')
      console.log(JSON.stringify(response.data))
      if(response.status !== 200) process.exitCode=1
      return
    }
  }
  fs.rmSync(job+'.job',{force:true})
  throw Error('No reply. Check server and turtle before retrying.')
}

// Functions / turtle session -------------------------------------------------
function serve() {
  const {WebSocketServer} = require('ws')

  const sockets = new WebSocketServer({noServer:true, maxPayload:16384, clientTracking:false})
  let client, pending, sequence = 0

  function complete(status, data) {
    if (!pending) return
    clearTimeout(pending.timer)
    pending.reply(status, data)
    pending = null
  }

  function connect(socket) {
    const session = {socket, paired:false, code:String(crypto.randomInt(100000,1000000)), tries:0}
    client = session
    const timeout = setTimeout(() => { if (!session.paired) socket.terminate() }, 300000)
    socket.on('error', () => socket.terminate())
    socket.on('close', () => {
      clearTimeout(timeout)
      if (client !== session) return
      client = null
      complete(503,'Disconnected. Check position before retrying.')
    })
    socket.on('message', (raw,binary) => {
      if (binary) return socket.terminate()
      let message
      try { message = JSON.parse(raw.toString()) } catch { return socket.terminate() }
      if (!message) return socket.terminate()
      if (message.type === 'hello' && session.turtle === undefined && Number.isSafeInteger(message.turtle)) {
        session.turtle = message.turtle
        socket.send(JSON.stringify({type:'code',code:session.code}))
      } else if (session.paired && message.type === 'result' && pending && message.id === pending.id) {
        complete(message.ok ? 200 : 409, message.result)
      }
    })
  }

  // Only the local CLI can issue one allowlisted action at a time.
  function dispatch({operation,argument},reply) {
    if (operation === 'check') return reply(200,{connected:!!client,turtle:client?.turtle,paired:!!client?.paired})
    if (operation === 'stop') {
      reply(200,'Stopped')
      client?.socket.terminate()
      server.close()
      return
    }
    if (client?.turtle === undefined || client.socket.readyState !== 1) return reply(503,'No turtle')
    if (operation === 'pair' && !client.paired) {
      if (argument !== client.code) {
        if (++client.tries >= 3) client.socket.terminate()
        return reply(403,'Pairing failed')
      }
      client.paired = true
      client.socket.send(JSON.stringify({type:'paired'}))
      return reply(200,{paired:client.turtle})
    }
    if (!client.paired || !actions.has(operation)) return reply(403,'Pair first or check action')
    if (pending) return reply(409,'Busy')
    const id = ++sequence
    pending = {id,reply,timer:setTimeout(() => {
      complete(504,'No reply. Check position before retrying.')
      client?.socket.terminate()
    },9000)}
    client.socket.send(JSON.stringify({type:'request',id,action:operation}))
  }

  const server = http.createServer((req,res) => { res.writeHead(403); res.end() })
  let poll
  function processQueue() {
    for(const file of fs.readdirSync(queue)) {
      if(!/^[a-f0-9-]{36}[.]job$/.test(file)) continue
      const job=path.join(queue,file.slice(0,-4))
      try {
        const data=JSON.parse(fs.readFileSync(job+'.job','utf8'))
        fs.unlinkSync(job+'.job')
        if(!Number.isFinite(data.expires) || data.expires<Date.now() || data.expires>Date.now()+3100) continue
        dispatch(data,(status,result)=>{
          fs.writeFileSync(job+'.part',JSON.stringify({status,data:result}))
          fs.renameSync(job+'.part',job+'.reply')
        })
      } catch(error) { console.error(error.message) }
    }
  }
  server.on('upgrade',(req,socket,head) => {
    if (req.url !== '/turtle' || req.headers.origin || client) return socket.destroy()
    sockets.handleUpgrade(req,socket,head,connect)
  })
  server.listen(port,host,() => {
    fs.mkdirSync(queue,{recursive:true,mode:0o700})
    poll=setInterval(processQueue,150)
    console.log('Listening on loopback port ' + port)
  })
  server.on('close',() => {
    clearInterval(poll)
  })
}

// Main loop / start the listener or send a single local command. --------------
if (operation === 'serve') serve()
else request().catch(error => { console.error(error.message); process.exitCode = 1 })


