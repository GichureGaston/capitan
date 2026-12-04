import { apiHandler } from '../../lib/http.js';
import { handleSpecies } from '../../lib/handlers.js';

export default apiHandler(handleSpecies);
