import assert from 'node:assert/strict';
import { after, before, test } from 'node:test';

import { createOpenFishServer } from '../lib/server.js';

let server;
let baseUrl;

before(async () => {
  server = createOpenFishServer();
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  baseUrl = `http://127.0.0.1:${server.address().port}`;
});

after(async () => {
  await new Promise((resolve, reject) =>
    server.close((error) => (error ? reject(error) : resolve())),
  );
});

async function get(path, init) {
  return fetch(`${baseUrl}${path}`, init);
}

async function json(path, init) {
  const response = await get(path, init);
  return { response, body: await response.json() };
}

test('serves API documentation at the root', async () => {
  const { response, body } = await json('/');
  assert.equal(response.status, 200);
  assert.equal(body.name, 'OpenFish');
  assert.equal(body.species, 83);
  assert.ok(body.endpoints.some((endpoint) => endpoint.path === '/v1/species'));
});

test('reports health', async () => {
  const { response, body } = await json('/health');
  assert.equal(response.status, 200);
  assert.equal(body.status, 'ok');
  assert.equal(body.species, 83);
  assert.equal(response.headers.get('cache-control'), 'no-store');
});

test('lists the full fish catalog', async () => {
  const { response, body } = await json('/v1/species');
  assert.equal(response.status, 200);
  assert.equal(body.meta.total, 83);
  assert.equal(body.meta.count, 83);
  assert.equal(body.data.length, 83);
  assert.ok(body.data.some((entry) => entry.id === 'pinnate-batfish'));
});

test('finds fish by common name', async () => {
  const { body } = await json('/v1/species?q=batfish');
  assert.equal(body.meta.total, 2);
  assert.deepEqual(
    body.data.map((entry) => entry.id).sort(),
    ['orbicular-batfish', 'pinnate-batfish'],
  );
});

test('filters by region and danger', async () => {
  const { body } = await json(
    '/v1/species?region=indo-pacific&danger=harmless&limit=100',
  );
  assert.ok(body.meta.total > 0);
  assert.ok(body.data.every((entry) => entry.regions.includes('indo-pacific')));
  assert.ok(body.data.every((entry) => entry.danger === 'harmless'));
});

test('supports comma-separated and repeated region filters', async () => {
  const comma = await json('/v1/species?region=indo-pacific,red-sea&limit=100');
  const repeated = await json(
    '/v1/species?region=indo-pacific&region=red-sea&limit=100',
  );
  assert.equal(comma.body.meta.total, repeated.body.meta.total);
  assert.ok(comma.body.meta.total > 0);
});

test('paginates results', async () => {
  const first = await json('/v1/species?limit=5');
  const second = await json('/v1/species?limit=5&offset=5');
  assert.equal(first.body.data.length, 5);
  assert.equal(second.body.data.length, 5);
  assert.equal(second.body.meta.total, 83);
  assert.equal(second.body.meta.offset, 5);
  assert.notEqual(first.body.data[0].id, second.body.data[0].id);
});

test('looks up a species by id', async () => {
  const { response, body } = await json('/v1/species/pinnate-batfish');
  assert.equal(response.status, 200);
  assert.equal(body.data.name, 'Pinnate Batfish');
  assert.equal(body.data.scientificName, 'Platax pinnatus');
  assert.match(body.data.imageUrl, /pinnate-batfish\.jpg$/);
  assert.equal(body.data.imageLicense, 'CC BY 2.5');
});

test('looks up a species by scientific name', async () => {
  const { response, body } = await json('/v1/species/Platax%20pinnatus');
  assert.equal(response.status, 200);
  assert.equal(body.data.id, 'pinnate-batfish');
});

test('looks up a species by common name', async () => {
  const { response, body } = await json('/v1/species/Pinnate%20Batfish');
  assert.equal(response.status, 200);
  assert.equal(body.data.id, 'pinnate-batfish');
});

test('supports the Vercel rewrite form using ?id=', async () => {
  const { response, body } = await json('/api/v1/species?id=pinnate-batfish');
  assert.equal(response.status, 200);
  assert.equal(body.data.id, 'pinnate-batfish');
});

test('supports the /v1/fish alias', async () => {
  const { body } = await json('/v1/fish?q=pinnate');
  assert.equal(body.meta.total, 1);
  assert.equal(body.data[0].id, 'pinnate-batfish');
});

test('lists region labels and counts', async () => {
  const { response, body } = await json('/v1/regions');
  assert.equal(response.status, 200);
  assert.ok(body.meta.total >= 8);
  const indoPacific = body.data.find((region) => region.tag === 'indo-pacific');
  assert.equal(indoPacific.label, 'Indo-Pacific');
  assert.ok(indoPacific.count > 0);
});

test('returns a JSON 404 for an unknown species', async () => {
  const { response, body } = await json('/v1/species/not-a-fish');
  assert.equal(response.status, 404);
  assert.equal(body.error.code, 'species_not_found');
});

test('returns a JSON 404 for an unknown path', async () => {
  const { response, body } = await json('/nope');
  assert.equal(response.status, 404);
  assert.equal(body.error.code, 'not_found');
});

test('rejects invalid pagination values', async () => {
  for (const path of [
    '/v1/species?limit=abc',
    '/v1/species?limit=0',
    '/v1/species?limit=101',
    '/v1/species?offset=-1',
  ]) {
    const { response, body } = await json(path);
    assert.equal(response.status, 400, path);
    assert.equal(body.error.code, 'invalid_parameter', path);
  }
});

test('adds CORS headers and answers preflight requests', async () => {
  const response = await get('/v1/species', {
    method: 'OPTIONS',
    headers: { Origin: 'https://example.com' },
  });
  assert.equal(response.status, 204);
  assert.equal(response.headers.get('access-control-allow-origin'), '*');
  assert.match(
    response.headers.get('access-control-allow-methods'),
    /GET/,
  );
});

test('rejects writes', async () => {
  const { response, body } = await json('/v1/species', { method: 'POST' });
  assert.equal(response.status, 405);
  assert.equal(body.error.code, 'method_not_allowed');
});
