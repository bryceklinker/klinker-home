import { loadAppSettings } from "./config";
import { createAppContext } from "./context";
import { Server } from "./server";

const settings = loadAppSettings();
const context = createAppContext(settings);
const server = new Server(context);
server.listen(settings.PORT);
