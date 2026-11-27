const CDN_MERMAID_URL = 'https://cdn.jsdelivr.net/npm/mermaid/dist/mermaid.min.js'
const LOCAL_MERMAID_URL = '/_static/mermaid.min.js'
const CDN_TIMEOUT_MS = 4000
const LOCAL_TIMEOUT_MS = 5000

let mermaidPromise = null

function isValidMermaid(m) {
  return Boolean(
    m &&
      typeof m.initialize === 'function' &&
      (typeof m.run === 'function' || typeof m.init === 'function')
  )
}

function loadScriptWithTimeout(src, timeoutMs) {
  return new Promise((resolve, reject) => {
    const script = document.createElement('script')
    script.type = 'text/javascript'
    script.async = true
    script.src = src

    let settled = false
    const cleanup = () => {
      script.onload = null
      script.onerror = null
    }

    const timer = setTimeout(() => {
      if (settled) return
      settled = true
      cleanup()
      script.remove()
      reject(new Error(`Timed out loading script: ${src} (${timeoutMs}ms)`))
    }, timeoutMs)

    script.onload = () => {
      if (settled) return
      settled = true
      clearTimeout(timer)
      cleanup()
      resolve()
    }

    script.onerror = () => {
      if (settled) return
      settled = true
      clearTimeout(timer)
      cleanup()
      script.remove()
      reject(new Error(`Failed to load script: ${src}`))
    }

    document.head.appendChild(script)
  })
}

async function loadFromCdn() {
  const controller = new AbortController()
  const timer = setTimeout(() => controller.abort(), CDN_TIMEOUT_MS)

  let scriptText
  let version = 'latest'
  try {
    const response = await fetch(CDN_MERMAID_URL, {
      signal: controller.signal,
      mode: 'cors',
      credentials: 'omit',
      cache: 'default',
    })
    if (!response.ok) {
      throw new Error(`CDN HTTP ${response.status}`)
    }
    version = response.headers.get('x-jsd-version') || version
    scriptText = await response.text()
  } finally {
    clearTimeout(timer)
  }

  const blob = new Blob([scriptText], { type: 'application/javascript' })
  const blobUrl = URL.createObjectURL(blob)
  try {
    await loadScriptWithTimeout(blobUrl, LOCAL_TIMEOUT_MS)
  } finally {
    URL.revokeObjectURL(blobUrl)
  }

  if (!isValidMermaid(window.mermaid)) {
    throw new Error('CDN script loaded, but window.mermaid API is invalid')
  }

  console.info(`[markdown-preview] mermaid loaded from CDN (${version})`)
  return window.mermaid
}

async function loadFromLocal() {
  await loadScriptWithTimeout(LOCAL_MERMAID_URL, LOCAL_TIMEOUT_MS)
  if (!isValidMermaid(window.mermaid)) {
    throw new Error('Local script loaded, but window.mermaid API is invalid')
  }
  console.info('[markdown-preview] mermaid loaded from local fallback')
  return window.mermaid
}

export function loadMermaid() {
  if (typeof window === 'undefined') {
    return Promise.reject(new Error('window is not available'))
  }
  if (isValidMermaid(window.mermaid)) {
    return Promise.resolve(window.mermaid)
  }
  if (mermaidPromise) {
    return mermaidPromise
  }

  mermaidPromise = loadFromCdn()
    .catch((cdnErr) => {
      console.warn(
        '[markdown-preview] CDN mermaid load failed, falling back to local bundle:',
        cdnErr
      )
      return loadFromLocal()
    })
    .catch((err) => {
      // Allow retry on subsequent renders if both CDN and local failed
      mermaidPromise = null
      throw err
    })

  return mermaidPromise
}
