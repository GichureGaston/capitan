import { createOpenFishServer } from './lib/server.js';

const port = Number(process.env.PORT || 3000);
const host = process.env.HOST || '0.0.0.0';

createOpenFishServer().listen(port, host, () => {
  console.log(`OpenFish listening on http://${host}:${port}`);
});
