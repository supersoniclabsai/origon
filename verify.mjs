#!/usr/bin/env node
// Independent, offline verification of Origon/1 JSON and signed text.
// Usage: node verify.mjs path/to/record.json [expected-public-key-in-base64] [--file <path>]
import { createHash, createPublicKey, verify } from 'node:crypto'
import { readFileSync, existsSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { fileURLToPath } from 'node:url'
import { execFileSync } from 'node:child_process'
import assert from 'node:assert/strict'
const hash = bytes => createHash('sha256').update(bytes).digest('hex')
const b64 = s => {
  assert.equal(typeof s, 'string')
  const b = Buffer.from(s, 'base64')
  assert.equal(b.toString('base64'), s, 'Invalid base64')
  return b
}
function checker(pk, expected) {
  if (expected) assert.equal(pk, expected, 'Unexpected public key')
  assert.equal(b64(pk).length, 32, 'Invalid key length')
  const key = createPublicKey({format:'jwk',key:{kty:'OKP',crv:'Ed25519',x:b64(pk).toString('base64url')}})
  return (s,sig) => assert.ok(verify(null, Buffer.from(s), key, b64(sig)), 'Invalid signature')
}
function timestamp(stamp,digest) {
  const dir = mkdtempSync(join(tmpdir(),'origon-'))
  try {
    const openssl = process.env.OPENSSL || (existsSync('/opt/homebrew/bin/openssl') ? '/opt/homebrew/bin/openssl' : 'openssl')
    const ca = fileURLToPath(new URL('Resources/freetsa.pem', import.meta.url))
    const file = join(dir,'tsr')
    const response=b64(stamp)
    assert.ok(response.length<=65536)
    writeFileSync(file,response,{mode:0o600})
    const run = args => execFileSync(openssl,['ts',...args],{encoding:'utf8',timeout:8000,stdio:['ignore','pipe','pipe']})
    run(['-verify','-in',file,'-digest',digest,'-CAfile',ca])
    const text = run(['-reply','-in',file,'-text'])
    assert.match(text,/Hash Algorithm: sha256/i)
    console.log('Verified FreeTSA timestamp',text.match(/Time stamp: (.*)/)?.[1])
  } finally {rmSync(dir,{recursive:true,force:true})}
}
function checkProject(wrapper,data,expected,candidate) {
  const {versions,mode,note} = data
  assert.ok(Array.isArray(versions) && versions.length>0)
  const pub=versions[0].publicKey
  const sig=checker(pub,expected)
  sig('Origon project proof v1\n'+wrapper.payload,wrapper.signature)
  const isHash=s=>typeof s==='string' && /^[a-f0-9]{64}$/.test(s)
  const nonce=s=>typeof s==='string' && /^[a-f0-9]{32}$/.test(s)
  let previous='', first, info
  for (const [i,v] of versions.entries()) {
    const {format,publicKey,events,seal,...other}=v
    assert.deepEqual(other,{})
    assert.equal(format,'origon/1')
    assert.equal(pub,publicKey)
    assert.equal(events.length,1)
    const {payload,signature,stamp,hash:id,...extra}=events[0]
    assert.deepEqual(extra,{})
    sig('origon/1\n'+pub+'\n'+id+' '+(stamp??'-'),seal)
    sig(payload,signature)
    assert.equal(hash(Buffer.concat([b64(signature),Buffer.from(payload)])),id)
    if(stamp!==undefined)timestamp(stamp,id)
    const r=JSON.parse(payload)
    assert.equal(r.type,'note')
    assert.equal(r.version,1)
    assert.equal(r.license,'Origon project v1')
    assert.equal(r.index,0)
    assert.equal(r.previous,'')
    assert.deepEqual(r.files,[])
    info=JSON.parse(r.requestID)
    first??=info
    assert.equal(info.format,'origon-project/1')
    assert.equal(info.project,first.project)
    assert.ok(nonce(info.series) && info.series===first.series)
    assert.equal(info.number,i+1)
    assert.equal(info.previous,previous,'Broken project history')
    assert.ok(['editor','agent','manual'].includes(info.trigger))
    assert.ok(info.trigger==='manual'?r.responseID==='':isHash(r.responseID))
    assert.ok(info.commit==='' || /^([a-f0-9]{40}|[a-f0-9]{64})$/.test(info.commit))
    assert.ok(info.decision==='' || isHash(info.decision))
    assert.ok(isHash(info.root) && Number.isInteger(info.total) && info.total>0 && info.total<=4096)
    previous=id
    if (i===versions.length-1) {
      console.log('Project',JSON.stringify(info.project),'version',info.number,'· declared signer',JSON.stringify(r.owner))
      if(!stamp)console.log('No independently verified timestamp for this version.')
    }
  }
  const leaf=f=>{
    assert.deepEqual(Object.keys(f).sort(),['bytes','digest','name','salt',...(f.visual===undefined?[]:['visual'])])
    assert.ok(typeof f.name==='string' && f.name.length>0 && !/[\x00-\x1f\\:]/.test(f.name))
    assert.ok(f.name.split('/').every(n=>n && !n.startsWith('.')))
    assert.ok(Number.isInteger(f.bytes) && f.bytes>=0 && f.bytes<=536870912)
    assert.ok(isHash(f.digest) && nonce(f.salt) && (f.visual===undefined||nonce(f.visual)))
    return hash(Buffer.from(['\0origon/file/1',f.salt,f.bytes,f.digest,f.visual??'-',f.name].join('\n')))
  }
  const pair=(a,b)=>{
    assert.ok(isHash(a) && isHash(b))
    return hash(Buffer.from('01'+a+b,'hex'))
  }
  const split=n=>2**Math.floor(Math.log2(n-1))
  const count=note===undefined?3:4
  let files=[]
  if (mode==='all'){
    files=data.files
    assert.equal(Object.keys(data).length,count+1)
    assert.equal(files.length,info.total)
    for(let i=1;i<files.length;i++)assert.ok(files[i-1].name<files[i].name)
    const tree=(start,n)=>n===1?leaf(files[start]):pair(tree(start,split(n)),tree(start+split(n),n-split(n)))
    assert.equal(tree(0,info.total),info.root,'Manifest mismatch')
  }else if(mode==='file'){
    assert.equal(Object.keys(data).length,count+3)
    assert.ok(Number.isInteger(data.index) && data.index>=0 && data.index<info.total)
    assert.ok(Array.isArray(data.path) && data.path.length<=12)
    let used=0
    const inclusion=(i,n)=>{
      if(n===1)return leaf(data.file)
      const k=split(n)
      if(i<k)return pair(inclusion(i,k),data.path[used++])
      const right=inclusion(i-k,n-k)
      return pair(data.path[used++],right)
    }
    assert.equal(inclusion(data.index,info.total),info.root,'Inclusion proof mismatch')
    assert.equal(used,data.path.length)
    files=[data.file]
  }else {
    assert.equal(mode,'summary')
    assert.equal(Object.keys(data).length,count)
  }
  if(note!==undefined){
    assert.ok(nonce(note.salt) && typeof note.text==='string' && note.text.trim().length>0 && note.text.length<=3000)
    assert.equal(hash('origon/decision/1\n'+note.salt+'\n'+note.text),info.decision)
    console.log('Signer statement',JSON.stringify(note.text))
  }
  if(candidate!==undefined){
    const bytes=readFileSync(candidate), digest=hash(bytes)
    const match=files.find(f=>f.digest===digest && f.bytes===bytes.length)
    assert.ok(match,'The supplied file does not match a disclosed fingerprint.')
    console.log('Exact file match',JSON.stringify(match.name))
  }
  console.log('Valid project certificate.',versions.length,'linked version(s). Project root',info.root)
  console.log(files.length,'of',info.total,'file fingerprints disclosed.')
  return pub
}

function checkFile(source,expected,candidate) {
  const root=JSON.parse(source)
  if ('payload' in root) {
    assert.deepEqual(Object.keys(root).sort(), ['payload','signature'])
    const data=JSON.parse(root.payload)
    if(data.format==='origon-project-proof/1')return checkProject(root,data,expected,candidate)
    assert.equal(candidate,undefined,'Choose a project certificate to compare a file.')
    assert.equal(data.format,'origon-receipt/1')
    assert.match(data.head,/^[0-9a-f]{64}$/)
    checker(data.publicKey,expected)(root.payload,root.signature)
    if(data.stamp!==undefined) timestamp(data.stamp,data.head)
    console.log('Valid receipt.',data.events,'event(s). Last hash',data.head)
    return data.publicKey
  }
  const bytes=candidate===undefined?undefined:readFileSync(candidate)
  const fileHash=bytes===undefined?undefined:hash(bytes)
  const matches=[]
  const {format,publicKey,events,seal,...extra}=JSON.parse(source)
  assert.equal(format,'origon/1')
  assert.deepEqual(extra,{})
  assert.ok(Array.isArray(events) && events.length>0)
  const sig=checker(publicKey,expected)
  sig('origon/1\n'+publicKey+'\n'+events.map(e=>e.hash+' '+(e.stamp??'-')).join('\n'),seal)
  let previous='', first
  for (const [i,e] of events.entries()){
    const {payload,signature,hash:digest,stamp,promptSignature,...other}=e
    assert.deepEqual(other,{})
    assert.equal(typeof payload,'string')
    sig(payload,signature)
    assert.equal(digest,hash(Buffer.concat([b64(signature),Buffer.from(payload)])))
    const row=JSON.parse(payload)
    first??=row
    assert.equal(row.version,1)
    assert.equal(row.previous,previous)
    assert.equal(row.index,i)
    for (const k of ['id','title','owner','notice','license','provider','model']) assert.equal(row[k],first[k])
    if (first.type==='prompt') assert.equal(row.type,i%2===0?'prompt':'answer')
    else assert.ok(events.length===1 && ['note','import','copy'].includes(row.type))
    if (['copy','prompt'].includes(row.type)){
      const marker='OG1-'+digest.substring(0,32).toUpperCase()
      let metadata
      try {metadata=JSON.parse(row.requestID)} catch {metadata=null}
      const mark=metadata?.footerMark===1
        ? String.fromCharCode(0x2063,0x2063,...Array.from(digest.slice(0,24),c=>0xfe00+parseInt(c,16)),0x2063)
        : ''
      sig(row.text+'\n\n[Origon '+marker+']\nFor '+row.provider+'\n'+row.notice+mark+'\nPublic key '+publicKey,promptSignature)
      console.log('Signed prompt',marker)
    }else assert.equal(promptSignature,undefined)
    if(bytes!==undefined){
      for(const file of row.files){
        if(file.bytes===bytes.length && file.digest===fileHash)
          matches.push({event:digest,type:row.type,previous:row.previous,name:file.name})
      }
    }
    if (stamp!==undefined) timestamp(stamp,digest)
    previous=digest
  }
  if(bytes!==undefined){
    assert.ok(matches.length,'No signed file matches the supplied bytes.')
    for(const match of matches) console.log('Exact file match',JSON.stringify(match))
  }
  console.log('Valid record.',events.length,'event(s). Last hash',previous)
  return publicKey
}
function checkText(source,expected) {
  if(source.includes('\r\n')) {
    try {return verifyText(source,expected)}
    catch {return verifyText(source.replace(/\r\n/g,'\n'),expected)}
  }
  return verifyText(source,expected)
}
function verifyText(s,expected) {
  const m=s.match(/^([\s\S]*\n\n\[Origon (OG1-[A-F0-9]{32})\]\nFor [\s\S]*\nPublic key ([A-Za-z0-9+\/=]+))\nEd25519 ([A-Za-z0-9+\/=]+)\n\[\/Origon\]$/)
  assert.ok(m,'Incomplete prompt footer')
  checker(m[3],expected)(m[1],m[4])
  console.log('Valid signed prompt.',m[2])
  return m[3]
}
try {
  const [filename,...args] = process.argv.slice(2)
  const expected=args[0]==='--file'?undefined:args.shift()
  if(args.length)assert.ok(args.length===2 && args[0]==='--file' && args[1],'Use --file <path> to check a disclosed fingerprint.')
  const candidate=args[1]
  assert.ok(filename,'Usage: node verify.mjs <record.json, receipt.json or prompt.txt> [expectedPublicKey]')
  const source=readFileSync(filename,'utf8')
  if(candidate)assert.ok(!source.endsWith('[/Origon]'),'Choose a project certificate to compare a file.')
  const key=source.endsWith('[/Origon]')?checkText(source,expected):checkFile(source,expected,candidate)
  console.log('Public key',key)
  if(!expected)console.log('Check this key through a separate trusted channel.')
} catch(e) {
  console.error('Verification failed.',String(e.message).split('\n')[0].slice(0,180))
  process.exitCode=1
}
