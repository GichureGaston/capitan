import { createServer } from 'node:http';

import { apiHandler } from './http.js';
import {
  handleDocs,
  handleHealth,
  handleNotFound,
  handleRegions,
  handleSpecies,
} from './handlers.js';

const docs = apiHandler(handleDocs);
const health = apiHandler(handleHealth);
const speciesRoute = apiHandler(handleSpecies);
const regions = apiHandler(handleRegions);
const notFound = apiHandler(handleNotFound);

function decode(value) {
  try {
    return decodeURIComponent(value);
  } catch {
    return value;
  }
}

function route(req, res) {
  const url = new URL(req.url || '/', 'http://localhost');
  req.query = Object.fromEntries(url.searchParams);

  let segments = url.pathname.split('/').filter(Boolean);
  if (segments[0] === 'api') segments = segments.slice(1);

  if (segments.length === 0) return docs(req, res);

  if (segments[0] === 'health' && segments.length === 1) {
    return health(req, res);
  }

  if (segments[0] === 'v1') {
    if (segments.length === 1) return docs(req, res);

    const resource = segments[1];

    if (resource === 'species' || resource === 'fish') {
      if (segments.length === 2) return speciesRoute(req, res);
      if (segments.length === 3) {
        return speciesRoute(req, res, decode(segments[2]));
      }
    }

    if (resource === 'regions' && segments.length === 2) {
      return regions(req, res);
    }
  }

  return notFound(req, res);
}

export function createOpenFishServer() {
  return createServer(route);
}
