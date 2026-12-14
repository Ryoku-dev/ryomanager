import "./vendor/lithic/web/lithic.css";
import "./app.css";
import Lithic from "./vendor/lithic/web/lithic.js";
import { mount } from "svelte";
import App from "./App.svelte";

import "./lib/styles/frame.css";
import "./lib/styles/processes.css";

document.documentElement.setAttribute("data-engraved", "");
void Lithic.init();
mount(App, {
  target: document.getElementById("app")!,
});
