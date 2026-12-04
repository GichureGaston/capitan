import { apiHandler } from '../lib/http.js';
import { handleDocs } from '../lib/handlers.js';

export default apiHandler(handleDocs);
