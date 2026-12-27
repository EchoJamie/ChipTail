import { copyFile, mkdir, readFile, rm, writeFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';

process.chdir(fileURLToPath(new URL('.', import.meta.url)));
const plist = await readFile('../Info.plist', 'utf8');
function version(key) {
  const value = plist.match(new RegExp(`<key>${key}</key>\\s*<string>([0-9.]+)</string>`))?.[1];
  if (!value) throw new Error(`无法从 Info.plist 读取 ${key}`);
  return value;
}

const page = (await readFile('index.html', 'utf8'))
  .replaceAll('{{version}}', version('CFBundleShortVersionString'))
  .replaceAll('{{macOS}}', version('LSMinimumSystemVersion').replace(/\.0$/, ''));

await rm('dist', { recursive: true, force: true });
await mkdir('dist/assets', { recursive: true });
for (const file of ['style.css', 'demo.js', 'assets/monitor.png', 'assets/settings.png',
                    'assets/runners.png', 'assets/hills.svg']) {
  await copyFile(file, 'dist/' + file);
}
await copyFile('../AppIcon.iconset/icon_128x128@2x.png', 'dist/assets/icon.png');
await copyFile('../LICENSE', 'dist/LICENSE.txt');
await writeFile('dist/index.html', page);
console.log('栗动官网已生成到 website/dist/');
