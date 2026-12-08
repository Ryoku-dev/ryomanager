import "./vendor/lithic/web/lithic.css";
import "./app.css";
import Lithic from "./vendor/lithic/web/lithic.js";
import { mount } from "svelte";
import App from "./App.svelte";

import "./lib/styles/lithic-manager.css";
import "./lib/styles/storefront-manager.css";

document.documentElement.dataset.design = "lithic";
void Lithic.init();
mount(App, {
  target: document.getElementById("app")!
});
