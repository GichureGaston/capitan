# OpenFish

A small, read-only JSON API for Capitán's fish catalog. It uses the same `assets/data/fish.json` file as the Flutter app, so the API and the app stay in sync.

**Live:** <https://openfish.vercel.app>

- **Runtime:** Node.js 22, no npm dependencies
- **Hosting:** Vercel Functions + rewrites
- **Data:** 83 fish species, with search, region/danger filters, and species lookup
- **Images:** served through jsDelivr from this repository; credit and licence fields are included in every response

## Endpoints

| Method | Path | Description |
| --- | --- | --- |
| `GET` | `/` | API documentation and examples |
| `GET` | `/health` | Health check |
| `GET` | `/v1/species` | List and filter fish |
| `GET` | `/v1/species/:id` | One species by id, common name, or scientific name |
| `GET` | `/v1/fish` | Alias for `/v1/species` |
| `GET` | `/v1/fish/:id` | Alias for `/v1/species/:id` |
| `GET` | `/v1/regions` | Region tags with labels and species counts |

### List filters

| Query parameter | Description |
| --- | --- |
| `q` | Case-insensitive search across common name, scientific name, and id |
| `region` | Region tag. Repeat it or comma-separate values to match any region |
| `danger` | `harmless`, `sting`, `venomous`, `bite`, `sharp`, or `poison` |
| `conservation` | Conservation status, case-insensitive |
| `limit` | Page size from 1 to 100. Default 100 |
| `offset` | Number of entries to skip. Default 0 |

### Examples

```bash
curl 'https://openfish.vercel.app/v1/species?q=batfish'
curl 'https://openfish.vercel.app/v1/species?region=indo-pacific&limit=10'
curl https://openfish.vercel.app/v1/species/pinnate-batfish
curl 'https://openfish.vercel.app/v1/species/Platax%20pinnatus'
curl https://openfish.vercel.app/v1/regions
```

Example response:

```json
{
  "data": [
    {
      "id": "pinnate-batfish",
      "href": "/v1/species/pinnate-batfish",
      "name": "Pinnate Batfish",
      "scientificName": "Platax pinnatus",
      "regions": ["indo-pacific", "tropical"],
      "danger": "harmless",
      "dangerLabel": "Harmless",
      "imageUrl": "https://cdn.jsdelivr.net/gh/GichureGaston/capitan@main/assets/images/pinnate-batfish.jpg",
      "imageCredit": "Liné1",
      "imageLicense": "CC BY 2.5",
      "imageSource": "https://commons.wikimedia.org/wiki/File:Platax_pinnatus03.jpg"
    }
  ],
  "meta": {
    "total": 1,
    "count": 1,
    "offset": 0,
    "limit": 100,
    "filters": {
      "q": "pinnate",
      "regions": [],
      "dangers": [],
      "conservations": []
    }
  }
}
```

## Local development

```bash
cd openfish
npm run dev
```

Then open <http://localhost:3000>. The `predev` hook copies the latest fish catalog from `../assets/data/fish.json`.

Run the tests with:

```bash
npm test
```

## Updating the catalog

Edit `assets/data/fish.json` in the app, then run:

```bash
cd openfish
npm run sync
```

`predev`, `pretest`, and `vercel-build` also run the sync automatically.

## Deploying to Vercel

The first time, log in and link the project from the `openfish` directory:

```bash
cd openfish
npx vercel login
npx vercel
npx vercel --prod
```

If you import the GitHub repository through the Vercel dashboard instead, set the **Root Directory** to `openfish` and keep the default Node.js build settings. The `vercel.json` rewrites expose the clean `/v1/...` routes.

The current production project deploys from the CLI and is not yet connected for GitHub auto-deploy. If the CLI tries to connect GitHub and fails while deploying from inside this repo, deploy from a clean copy instead:

```bash
cd ..
rm -rf /tmp/openfish-deploy
cp -a openfish /tmp/openfish-deploy
cd /tmp/openfish-deploy
npx vercel deploy --prod
```

### Image host

By default, `imageUrl` points to this repository through jsDelivr:

```text
https://cdn.jsdelivr.net/gh/GichureGaston/capitan@main/assets/images
```

Set `OPENFISH_IMAGE_BASE_URL` in Vercel if you move the photos to another host or want to pin a different branch/tag.

## Licence

The API code is Apache-2.0, matching the app. Fish photos keep their original Wikimedia Commons licences; each response includes `imageCredit`, `imageLicense`, and `imageSource`.
