const profile = 'https://github.com/sponsors/Vdcds'

export default {
  async fetch() {
    // Unpublished listings redirect to the developer's ordinary GitHub profile.
    let status = 0
    try {
      const response = await fetch(profile, {
        method: 'HEAD',
        redirect: 'manual',
        signal: AbortSignal.timeout(3500),
      })
      status = response.status
    } catch {
      // A failed check should never take down the free support option.
    }
    const known = status === 200 || status === 302 || status === 404
    return Response.json(
      { url: status === 200 ? profile : null },
      { headers: { 'Cache-Control': known ? 'public, max-age=60, s-maxage=600' : 'no-store' } },
    )
  },
}
