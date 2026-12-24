import sizes from '../.build/video-sizes.json' with { type: 'json' }

// Workers Static Assets ignores Range. Safari probes the first two bytes,
// and switching themes mid-film needs a seek into the other video.
export default {
  async fetch(request, env) {
    const size = sizes[new URL(request.url).pathname]
    if (!size || !['GET', 'HEAD'].includes(request.method)) return env.ASSETS.fetch(request)
    const asset = await env.ASSETS.fetch(request)
    if (asset.status !== 200) return asset
    const headers = new Headers(asset.headers)
    headers.set('Accept-Ranges', 'bytes')
    const range = request.headers.get('Range')?.match(/^bytes=(\d*)-(\d*)$/i)
    const validator = request.headers.get('If-Range')
    if (request.method === 'HEAD' || !range || (!range[1] && !range[2]) ||
        (validator && validator !== headers.get('ETag'))) {
      return new Response(asset.body, { headers })
    }
    const start = range[1] ? Number(range[1]) : Math.max(0, size - Number(range[2]))
    const end = range[1] && range[2] ? Math.min(size - 1, Number(range[2])) : size - 1
    headers.delete('Content-Length')
    if (start > end) {
      await asset.body.cancel()
      headers.set('Content-Range', `bytes */${size}`)
      return new Response(null, { status: 416, headers })
    }
    headers.set('Content-Range', `bytes ${start}-${end}/${size}`)
    const stream = new FixedLengthStream(end - start + 1)
    streamRange(asset.body, stream.writable, start, end)
    return new Response(stream.readable, { status: 206, headers })
  }
}

async function streamRange(body, output, start, end) {
  const reader = body.getReader()
  const writer = output.getWriter()
  try {
    let offset = 0
    while (offset <= end) {
      const { value, done } = await reader.read()
      if (done) break
      if (offset + value.length > start) {
        await writer.write(value.subarray(Math.max(0, start - offset), end + 1 - offset))
      }
      offset += value.length
    }
    await writer.close()
  } catch (error) {
    await writer.abort(error)
  } finally {
    await reader.cancel()
  }
}
