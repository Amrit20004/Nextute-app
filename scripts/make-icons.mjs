// Builds the app icon and splash images from the Nextute logo for @capacitor/assets.
import sharp from 'sharp'
import { mkdirSync } from 'node:fs'

const LOGO = 'https://fmzujywipwbxlgmeigkp.supabase.co/storage/v1/object/public/brand/logo-wordmark.png'
const res = await fetch(LOGO)
if (!res.ok) throw new Error('Could not download logo: ' + res.status)
const logo = Buffer.from(await res.arrayBuffer())
mkdirSync('assets', { recursive: true })

async function place(size, logoWidth, out, background) {
  const mark = await sharp(logo).resize({ width: logoWidth }).png().toBuffer()
  const img = sharp({ create: { width: size, height: size, channels: 4, background } }).composite([{ input: mark, gravity: 'center' }])
  const flat = background.alpha === 0 ? img : img.flatten({ background })
  await flat.png().toFile(out)
}
const white = { r: 255, g: 255, b: 255, alpha: 1 }
const clear = { r: 0, g: 0, b: 0, alpha: 0 }

await place(1024, 820, 'assets/icon-only.png', white)          // iOS + legacy Android icon
await place(1024, 600, 'assets/icon-foreground.png', clear)    // Android adaptive icon (safe zone)
await sharp({ create: { width: 1024, height: 1024, channels: 4, background: white } }).png().toFile('assets/icon-background.png')
await place(2732, 1100, 'assets/splash.png', white)
await place(2732, 1100, 'assets/splash-dark.png', white)
console.log('Icons and splash generated in ./assets')
