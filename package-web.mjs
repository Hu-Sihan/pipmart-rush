import { readFileSync, writeFileSync, mkdirSync } from 'node:fs'
import { gzipSync, gunzipSync } from 'node:zlib'
import { createHash } from 'node:crypto'
import { fileURLToPath } from 'node:url'

// The 11i GitHub importer accepts 12 MB and skips .pck files.
process.chdir(fileURLToPath(new URL('.', import.meta.url)))
mkdirSync('runtime', {recursive: true})
const assets = {}
for (const [file, name] of [['index.wasm', 'godot'], ['index.pck', 'pack']]) {
  const source = readFileSync('web/' + file)
  const packed = gzipSync(source, {level: 9})
  const digest = createHash('sha256').update(packed).digest()
  const path = 'runtime/' + name + '-' + digest.toString('hex').slice(0, 20) + '.bin'
  writeFileSync(path, packed)
  if (!gunzipSync(readFileSync(path)).equals(source)) throw Error('Invalid package: ' + path)
  assets[file] = {path, integrity: 'sha256-' + digest.toString('base64')}
  console.log(path, packed.length, 'bytes')
}

let js = readFileSync('web/index.js', 'utf8')
const start = 'return fetch(file).then(function (response) {'
const load = `async function loadAsset() {
			const asset = ${JSON.stringify(assets)}[file]
			if (!asset) return fetch(file)
			if (['localhost', '127.0.0.1', '[::1]'].includes(location.hostname)) {
				const local = await fetch(file)
				if (local.ok) return local
			}
			const mirrors = [
				'https://cdn.jsdelivr.net/gh/Hu-Sihan/pipmart-rush@main/',
				'https://raw.githubusercontent.com/Hu-Sihan/pipmart-rush/main/'
			]
			for (const url of mirrors) {
				try {
					const res = await fetch(url + asset.path, {integrity: asset.integrity, credentials: 'omit'})
					if (res.ok) return new Response(res.body.pipeThrough(new DecompressionStream('gzip')), {
						headers: {'Content-Type': file.endsWith('.wasm') ? 'application/wasm' : 'application/octet-stream'}
					})
				} catch (_) {}
			}
			throw new Error('Could not download ' + file + '. Please reload.')
		}
		return loadAsset().then(function (response) {`
// One file to sync keeps the webhook within GitHub's 10-second response window.
let html = readFileSync('web/index.html', 'utf8')
const tag = '<script src="index.js"></script>'
if (html.includes(tag) && js.includes(start)) {
  const data = (file, type) => 'data:' + type + ';base64,' + readFileSync('web/' + file, 'base64')
  js = js.replace(start, () => load)
  for (const suffix of ['.audio.worklet.js', '.audio.position.worklet.js']) {
    js = js.replace('`\${loadPath}' + suffix + '`', JSON.stringify(data('index' + suffix, 'application/javascript')))
  }
  for (const file of ['index.png', 'index.icon.png', 'index.apple-touch-icon.png']) {
    html = html.replace('"' + file + '"', JSON.stringify(data(file, 'image/png')))
  }
  html = html.replace(tag, () => '<script>' + js.replace(/<\/script/gi, '<\\/script') + '</script>')
}
if (!html.includes(load) || html.includes('.audio.worklet.js`') || html.includes('.audio.position.worklet.js`') ||
    /(?:src|href)="index\./.test(html)) throw Error('Check the Godot Web export before publishing.')
const size = Buffer.byteLength(html)
if (size > 12_000_000) throw Error('11i sync exceeds 12 MB')
writeFileSync('web/index.html', html)
console.log('11i root', size, 'bytes.')
