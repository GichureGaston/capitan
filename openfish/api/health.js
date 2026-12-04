import { apiHandler } from '../lib/http.js';
import { handleHealth } from '../lib/handlers.js';

export default apiHandler(handleHealth);
