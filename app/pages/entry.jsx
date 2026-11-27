import React from 'react'
import { createRoot } from 'react-dom/client'
import PreviewPage from './index.jsx'

const rootEl = document.getElementById('__next')
if (rootEl) {
  createRoot(rootEl).render(<PreviewPage />)
}
