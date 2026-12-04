/**
 * Cloudflare Worker for SmartGym OS — 15-Second Compressed Trainer Machine Videos
 *
 * Bindings required in wrangler.toml:
 *   [[r2_buckets]]
 *   binding = "MACHINE_VIDEOS"
 *   bucket_name = "smartgym-machine-videos"
 *
 * Environment variables:
 *   PUBLIC_VIDEO_BASE_URL = "https://videos.smartgymos.in"
 *
 * Zero egress / bandwidth fees on Cloudflare R2:
 *   - 10 GB free storage (covers ~250 gyms x 25 machines x 1.5 MB)
 *   - $0.015/GB/mo beyond 10 GB (~₹50/mo for 1,000 gyms)
 *   - $0.00 egress for unlimited member video views
 */

const MAX_BYTES = 5 * 1024 * 1024; // 5 MB max

function slug(raw) {
  return String(raw || '')
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, '_')
    .replace(/^_+|_+$/g, '') || 'item';
}

export default {
  async fetch(request, env) {
    const corsHeaders = {
      'Access-Control-Allow-Origin': '*',
      'Access-Control-Allow-Methods': 'PUT, GET, OPTIONS',
      'Access-Control-Allow-Headers': 'Authorization, Content-Type',
    };

    if (request.method === 'OPTIONS') {
      return new Response(null, { status: 204, headers: corsHeaders });
    }

    if (request.method !== 'PUT') {
      return new Response(JSON.stringify({ error: 'Method not allowed' }), {
        status: 405,
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      });
    }

    const auth = request.headers.get('Authorization') || '';
    if (!auth.startsWith('Bearer ') || auth.length < 30) {
      return new Response(JSON.stringify({ error: 'Missing Firebase auth token' }), {
        status: 401,
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      });
    }

    const url = new URL(request.url);
    const gymId = slug(url.searchParams.get('gymId'));
    const code = slug(url.searchParams.get('code'));
    if (!gymId || !code) {
      return new Response(JSON.stringify({ error: 'gymId and code are required' }), {
        status: 400,
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      });
    }

    const contentLength = Number(request.headers.get('Content-Length') || '0');
    if (contentLength > MAX_BYTES) {
      return new Response(JSON.stringify({ error: 'Video exceeds 5 MB limit' }), {
        status: 413,
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      });
    }

    const body = await request.arrayBuffer();
    if (body.byteLength === 0 || body.byteLength > MAX_BYTES) {
      return new Response(JSON.stringify({ error: 'Invalid video payload size' }), {
        status: 413,
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      });
    }

    const objectKey = `${gymId}/${code}.mp4`;
    await env.MACHINE_VIDEOS.put(objectKey, body, {
      httpMetadata: {
        contentType: 'video/mp4',
        cacheControl: 'public, max-age=31536000, immutable',
      },
    });

    const base = (env.PUBLIC_VIDEO_BASE_URL || 'https://videos.smartgymos.in').replace(/\/+$/, '');
    const videoUrl = `${base}/${objectKey}`;

    return new Response(JSON.stringify({ ok: true, videoUrl }), {
      status: 200,
      headers: { ...corsHeaders, 'Content-Type': 'application/json' },
    });
  },
};
