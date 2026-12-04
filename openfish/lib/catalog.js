import fish from '../data/catalog.js';

const IMAGE_BASE_URL = (
  process.env.OPENFISH_IMAGE_BASE_URL ||
  'https://cdn.jsdelivr.net/gh/GichureGaston/capitan@main/assets/images'
).replace(/\/+$/, '');

const DANGER_LABELS = {
  harmless: 'Harmless',
  sting: 'Stings',
  venomous: 'Venomous',
  bite: 'Bites when provoked',
  sharp: 'Sharp / spiny',
  poison: 'Poisonous to eat',
};

export const REGION_LABELS = {
  global: 'Worldwide',
  tropical: 'Tropical seas',
  caribbean: 'Caribbean & W. Atlantic',
  'tropical-atlantic': 'Tropical Atlantic',
  'indo-pacific': 'Indo-Pacific',
  'red-sea': 'Red Sea',
  mediterranean: 'Mediterranean',
  'east-pacific': 'E. Pacific & Americas',
  'australia-temperate': 'S. Australia',
  temperate: 'Temperate waters',
};

function imageUrl(entry) {
  if (!entry.image) return null;
  const filename = entry.image.split('/').pop();
  return `${IMAGE_BASE_URL}/${encodeURIComponent(filename)}`;
}

function present(entry) {
  const danger = entry.danger || 'harmless';
  const regions = entry.regions || ['global'];

  return {
    id: entry.id,
    href: `/v1/species/${entry.id}`,
    name: entry.name,
    scientificName: entry.scientificName,
    emoji: entry.emoji || '🐠',
    regions,
    regionLabels: regions.map((tag) => REGION_LABELS[tag] || tag),
    danger,
    dangerLabel: DANGER_LABELS[danger] || 'Harmless',
    size: entry.size || null,
    diet: entry.diet || null,
    habitat: entry.habitat || null,
    conservation: entry.conservation || null,
    description: entry.description,
    funFact: entry.funFact || '',
    imageUrl: imageUrl(entry),
    imageCredit: entry.imageCredit || null,
    imageLicense: entry.imageLicense || null,
    imageSource: entry.imageSource || null,
  };
}

export const species = fish.map(present);

export function findSpecies(id) {
  if (typeof id !== 'string') return null;
  const needle = id.trim().toLowerCase();
  if (!needle) return null;

  return (
    species.find((entry) => entry.id.toLowerCase() === needle) ||
    species.find((entry) => entry.scientificName.toLowerCase() === needle) ||
    species.find((entry) => entry.name.toLowerCase() === needle) ||
    null
  );
}

export function regionSummary() {
  const counts = new Map();
  for (const entry of species) {
    for (const tag of entry.regions) {
      counts.set(tag, (counts.get(tag) || 0) + 1);
    }
  }

  return [...counts.entries()]
    .map(([tag, count]) => ({
      tag,
      label: REGION_LABELS[tag] || tag,
      count,
    }))
    .sort((a, b) => a.label.localeCompare(b.label));
}
