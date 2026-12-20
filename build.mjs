import { build } from 'esbuild'
import { readFileSync, mkdirSync, writeFileSync } from 'node:fs'
import { createServer } from 'node:http'

const read = file => readFileSync(file,'utf8')
const base64 = file => readFileSync(file).toString('base64')
const pack = await build({ entryPoints:['app.js'], bundle:true, minify:true, format:'iife',
  target:'es2022', legalComments:'inline', write:false })
const template = read('index.html')
const styles = read('style.css').replace('FONT_DATA',base64('node_modules/@fontsource/fredoka/files/fredoka-latin-600-normal.woff2'))
const html = template.replace('/* STYLES */',()=>styles)
  .replace('/* ASSET */',()=>base64('assets/world.bin'))
  .replace('/* APP */',()=>pack.outputFiles[0].text.replace(/<\/script/gi,'<\\/script'))
mkdirSync('dist',{recursive:true})
writeFileSync('dist/index.html',html)
console.log('PipMart Rush · single HTML · '+Math.round(Buffer.byteLength(html)/1024)+' KiB')
if(process.argv.includes('--serve')){
  createServer((req,res)=>{
    res.writeHead(200,{'Content-Type':'text/html; charset=utf-8','Cache-Control':'no-store'})
    res.end(readFileSync('dist/index.html'))
  }).listen(4688,'127.0.0.1',()=>console.log('http://127.0.0.1:4688'))
}
