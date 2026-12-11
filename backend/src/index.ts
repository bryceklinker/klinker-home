import { createAppContextFromEnv } from "./context";
import { Server } from "./server";

const context = createAppContextFromEnv();
const server = new Server(context);
server.listen(Number(process.env["PORT"] ?? 3000));
