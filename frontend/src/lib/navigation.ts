export const pages = [
  { id: "system", title: "Overview", gloss: "概観", terms: "system hardware computer kernel uptime" },
  {
    id: "performance",
    title: "Performance",
    gloss: "性能",
    terms: "cpu memory gpu network disk power temperature sensors",
  },
  {
    id: "processes",
    title: "Processes",
    gloss: "処理",
    terms: "tasks applications tree priority suspend resume stop end",
  },
  {
    id: "history",
    title: "History",
    gloss: "履歴",
    terms: "events past spikes load record activity boots journal hours",
  },
  { id: "connections", title: "Connections", gloss: "接続", terms: "tcp udp ports sockets network listening suspicious block cut firewall" },
  { id: "files", title: "Open files", gloss: "使用中", terms: "owner handles folder file lock" },
  { id: "services", title: "Services", gloss: "常駐", terms: "system user units running failed" },
  { id: "startup", title: "Startup", gloss: "起動", terms: "login sign-in autostart xdg launch environment variables" },
  {
    id: "storage",
    title: "Storage",
    gloss: "容量",
    terms:
      "volumes disk space drives partitions format resize letter usb eject folders scan trash files large packages apps installed remove updates cache",
  },
  {
    id: "power",
    title: "Power",
    gloss: "電源",
    terms: "profile balance battery charge mode cpu gpu sleep governor energy graphics",
  },
  { id: "about", title: "About", gloss: "概要", terms: "version updates release commands ryoni" },
] as const;

export type Page = (typeof pages)[number]["id"];
export const ordinal = (index: number) => String(index).padStart(2, "0");
