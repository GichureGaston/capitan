import {
  ApiError,
  integerParam,
  listParam,
  queryParams,
  sendJson,
} from './http.js';
import { findSpecies, regionSummary, species } from './catalog.js';

function firstValue(value) {
  return Array.isArray(value) ? value[0] : value;
}

function speciesId(req, explicitId) {
  const value = explicitId ?? req.query?.id;
  return firstValue(value);
}

export function handleDocs(req, res) {
  sendJson(res, 200, {
    name: 'OpenFish',
    version: '1.0.0',
    description:
      "A read-only JSON API for Capitán's fish catalog, built from the same data bundled with the app.",
    species: species.length,
    source: 'https://github.com/GichureGaston/capitan',
    license: 'Apache-2.0',
    imageNote:
      'Photos keep their original Wikimedia Commons licences. Each entry includes imageCredit, imageLicense, and imageSource. The default image host is jsDelivr; set OPENFISH_IMAGE_BASE_URL to override it.',
    endpoints: [
      {
        method: 'GET',
        path: '/v1/species',
        description: 'List and filter fish species.',
      },
      {
        method: 'GET',
        path: '/v1/species/:id',
        description: 'Look up one species by id, common name, or scientific name.',
      },
      {
        method: 'GET',
        path: '/v1/fish',
        description: 'Alias for /v1/species.',
      },
      {
        method: 'GET',
        path: '/v1/fish/:id',
        description: 'Alias for /v1/species/:id.',
      },
      {
        method: 'GET',
        path: '/v1/regions',
        description: 'List region tags with their labels and species counts.',
      },
      {
        method: 'GET',
        path: '/health',
        description: 'Health check.',
      },
    ],
    filters: {
      q: 'Case-insensitive search across common name, scientific name, and id.',
      region: 'Region tag. Repeat it or comma-separate values to match any region.',
      danger: 'Danger tag: harmless, sting, venomous, bite, sharp, or poison.',
      conservation: 'Conservation status, case-insensitive.',
      limit: 'Page size from 1 to 100. Default 100.',
      offset: 'Number of entries to skip. Default 0.',
    },
    examples: [
      '/v1/species?q=batfish',
      '/v1/species?region=indo-pacific&limit=10',
      '/v1/species/pinnate-batfish',
      '/v1/species/Platax%20pinnatus',
    ],
  });
}

export function handleHealth(req, res) {
  sendJson(
    res,
    200,
    {
      status: 'ok',
      species: species.length,
      timestamp: new Date().toISOString(),
    },
    { 'Cache-Control': 'no-store' },
  );
}

export function handleSpecies(req, res, explicitId) {
  const id = speciesId(req, explicitId);

  if (id !== undefined && id !== null && String(id).trim() !== '') {
    const entry = findSpecies(String(id));
    if (!entry) {
      throw new ApiError(404, 'species_not_found', `No fish found for "${id}".`);
    }
    sendJson(res, 200, { data: entry });
    return;
  }

  const params = queryParams(req);
  const q = (params.get('q') || '').trim();
  const regions = listParam(params, 'region');
  const dangers = listParam(params, 'danger');
  const conservations = listParam(params, 'conservation');
  const offset = integerParam(params, 'offset', { fallback: 0, min: 0 });
  const limit = integerParam(params, 'limit', { fallback: 100, min: 1, max: 100 });

  let matches = species;

  if (q) {
    const needle = q.toLowerCase();
    matches = matches.filter(
      (entry) =>
        entry.name.toLowerCase().includes(needle) ||
        entry.scientificName.toLowerCase().includes(needle) ||
        entry.id.toLowerCase().includes(needle),
    );
  }

  if (regions.length > 0) {
    matches = matches.filter((entry) =>
      entry.regions.some((region) => regions.includes(region)),
    );
  }

  if (dangers.length > 0) {
    matches = matches.filter((entry) => dangers.includes(entry.danger));
  }

  if (conservations.length > 0) {
    matches = matches.filter(
      (entry) =>
        entry.conservation &&
        conservations.includes(entry.conservation.toLowerCase()),
    );
  }

  const total = matches.length;
  const page = matches.slice(offset, offset + limit);

  sendJson(res, 200, {
    data: page,
    meta: {
      total,
      count: page.length,
      offset,
      limit,
      filters: {
        q: q || null,
        regions,
        dangers,
        conservations,
      },
    },
  });
}

export function handleRegions(req, res) {
  const regions = regionSummary();
  sendJson(res, 200, {
    data: regions,
    meta: {
      total: regions.length,
    },
  });
}

export function handleNotFound(req, res) {
  sendJson(res, 404, {
    error: {
      code: 'not_found',
      message: 'No OpenFish endpoint matches this path. Try GET /.',
    },
  });
}
