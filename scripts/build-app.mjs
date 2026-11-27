import fs from 'node:fs'
import path from 'node:path'
import { fileURLToPath } from 'node:url'
import * as esbuild from 'esbuild'

const __dirname = path.dirname(fileURLToPath(import.meta.url))
const rootDir = path.resolve(__dirname, '..')
const appDir = path.join(rootDir, 'app')
const outDir = path.join(appDir, 'out')
const nextOutDir = path.join(outDir, '_next')

fs.rmSync(outDir, { recursive: true, force: true })
fs.mkdirSync(nextOutDir, { recursive: true })

await esbuild.build({
  entryPoints: [path.join(appDir, 'pages', 'entry.jsx')],
  bundle: true,
  minify: true,
  sourcemap: false,
  platform: 'browser',
  target: ['es2020'],
  outfile: path.join(nextOutDir, 'app.js'),
  loader: {
    '.js': 'jsx',
    '.jsx': 'jsx',
  },
  define: {
    'process.env.NODE_ENV': '"production"',
  },
})

const indexHtml = `<!DOCTYPE html>
<html>
<head>
  <meta charset="utf-8" />
  <title>Markdown Preview</title>
  <link rel="shortcut icon" type="image/ico" href="/_static/favicon.ico" />
  <link rel="stylesheet" href="/_static/page.css" />
  <link rel="stylesheet" href="/_static/markdown.css" />
  <link rel="stylesheet" href="/_static/highlight.css" />
  <link rel="stylesheet" href="/_static/katex@0.15.3.css" />
  <link rel="stylesheet" href="/_static/sequence-diagram-min.css" />
  <script type="text/javascript" src="/_static/underscore-min.js"></script>
  <script type="text/javascript" src="/_static/webfont.js"></script>
  <script type="text/javascript" src="/_static/snap.svg.min.js"></script>
  <script type="text/javascript" src="/_static/tweenlite.min.js"></script>
  <script type="text/javascript" src="/_static/mermaid.min.js"></script>
  <script type="text/javascript" src="/_static/sequence-diagram-min.js"></script>
  <script type="text/javascript" src="/_static/katex@0.15.3.js"></script>
  <script type="text/javascript" src="/_static/mhchem.min.js"></script>
  <script type="text/javascript" src="/_static/raphael@2.3.0.min.js"></script>
  <script type="text/javascript" src="/_static/flowchart@1.13.0.min.js"></script>
  <script type="text/javascript" src="/_static/viz.js"></script>
  <script type="text/javascript" src="/_static/full.render.js"></script>
</head>
<body>
  <div id="__next"></div>
  <script type="text/javascript" src="/_next/app.js" defer></script>
</body>
</html>
`

const notFoundHtml = `<!DOCTYPE html>
<html>
<head>
  <meta charset="utf-8" />
  <title>404 Not Found</title>
</head>
<body>
  <div>404</div>
</body>
</html>
`

fs.writeFileSync(path.join(outDir, 'index.html'), indexHtml, 'utf8')
fs.writeFileSync(path.join(outDir, '404.html'), notFoundHtml, 'utf8')

console.log('Built frontend app to app/out/')
