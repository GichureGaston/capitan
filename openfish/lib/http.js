const CORS_HEADERS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Methods': 'GET, OPTIONS',
  'Access-Control-Allow-Headers': 'Content-Type',
  'Access-Control-Max-Age': '86400',
};

export class ApiError extends Error {
  constructor(status, code, message, details) {
    super(message);
    this.name = 'ApiError';
    this.status = status;
    this.code = code;
    this.details = details;
  }
}

export function applyCors(res) {
  for (const [name, value] of Object.entries(CORS_HEADERS)) {
    res.setHeader(name, value);
  }
  res.setHeader('X-Content-Type-Options', 'nosniff');
  res.setHeader('X-OpenFish-Version', '1.0.0');
}

export function sendJson(res, status, body, extraHeaders = {}) {
  const payload = JSON.stringify(body);
  res.statusCode = status;
  res.setHeader('Content-Type', 'application/json; charset=utf-8');
  res.setHeader('Content-Length', Buffer.byteLength(payload));
  res.setHeader(
    'Cache-Control',
    status >= 400 ? 'no-store' : 'public, max-age=300, stale-while-revalidate=86400',
  );
  for (const [name, value] of Object.entries(extraHeaders)) {
    res.setHeader(name, value);
  }
  res.end(payload);
}

export function queryParams(req) {
  const url = new URL(req.url || '/', 'http://localhost');
  return url.searchParams;
}

export function listParam(params, name) {
  return params
    .getAll(name)
    .flatMap((value) => value.split(','))
    .map((value) => value.trim().toLowerCase())
    .filter(Boolean);
}

export function integerParam(params, name, { fallback, min, max }) {
  const raw = params.get(name);
  if (raw === null || raw === '') return fallback;
  if (!/^\d+$/.test(raw)) {
    throw new ApiError(400, 'invalid_parameter', `${name} must be a whole number.`);
  }
  const value = Number(raw);
  if (!Number.isSafeInteger(value) || value < min || (max !== undefined && value > max)) {
    const range = max === undefined ? `at least ${min}` : `between ${min} and ${max}`;
    throw new ApiError(400, 'invalid_parameter', `${name} must be ${range}.`);
  }
  return value;
}

export function apiHandler(handler) {
  return async function wrapped(req, res, ...args) {
    applyCors(res);

    if (req.method === 'OPTIONS') {
      res.statusCode = 204;
      res.setHeader('Content-Length', '0');
      res.end();
      return;
    }

    if (req.method !== 'GET') {
      sendJson(res, 405, {
        error: {
          code: 'method_not_allowed',
          message: 'OpenFish is read-only. Use GET or OPTIONS.',
        },
      });
      return;
    }

    try {
      await handler(req, res, ...args);
    } catch (error) {
      if (error instanceof ApiError) {
        sendJson(res, error.status, {
          error: {
            code: error.code,
            message: error.message,
            ...(error.details ? { details: error.details } : {}),
          },
        });
        return;
      }

      console.error('OpenFish error:', error);
      sendJson(res, 500, {
        error: {
          code: 'internal_error',
          message: 'Something went wrong while serving this request.',
        },
      });
    }
  };
}
