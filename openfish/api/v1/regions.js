import { apiHandler } from '../../lib/http.js';
import { handleRegions } from '../../lib/handlers.js';

export default apiHandler(handleRegions);
