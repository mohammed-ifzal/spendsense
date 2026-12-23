import { withCors } from "../_shared/http.ts";
import { handle } from "./handler.ts";

Deno.serve(withCors(handle));
