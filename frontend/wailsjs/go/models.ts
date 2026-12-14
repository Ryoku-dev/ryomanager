export namespace main {
	
	export class DayUsage {
	    date: string;
	    hours: number;
	
	    static createFrom(source: any = {}) {
	        return new DayUsage(source);
	    }
	
	    constructor(source: any = {}) {
	        if ('string' === typeof source) source = JSON.parse(source);
	        this.date = source["date"];
	        this.hours = source["hours"];
	    }
	}
	export class ActivityReport {
	    source: string;
	    since: string;
	    boots: number;
	    days: DayUsage[];
	
	    static createFrom(source: any = {}) {
	        return new ActivityReport(source);
	    }
	
	    constructor(source: any = {}) {
	        if ('string' === typeof source) source = JSON.parse(source);
	        this.source = source["source"];
	        this.since = source["since"];
	        this.boots = source["boots"];
	        this.days = this.convertValues(source["days"], DayUsage);
	    }
	
		convertValues(a: any, classs: any, asMap: boolean = false): any {
		    if (!a) {
		        return a;
		    }
		    if (a.slice && a.map) {
		        return (a as any[]).map(elem => this.convertValues(elem, classs));
		    } else if ("object" === typeof a) {
		        if (asMap) {
		            for (const key of Object.keys(a)) {
		                a[key] = new classs(a[key]);
		            }
		            return a;
		        }
		        return new classs(a);
		    }
		    return a;
		}
	}
	export class AddressDetail {
	    names: string[];
	    network: string;
	    owner: string;
	    country: string;
	    contact: string;
	
	    static createFrom(source: any = {}) {
	        return new AddressDetail(source);
	    }
	
	    constructor(source: any = {}) {
	        if ('string' === typeof source) source = JSON.parse(source);
	        this.names = source["names"];
	        this.network = source["network"];
	        this.owner = source["owner"];
	        this.country = source["country"];
	        this.contact = source["contact"];
	    }
	}
	export class InstalledApp {
	    key: string;
	    canRemove: boolean;
	    summary: string;
	    name: string;
	    package: string;
	    source: string;
	    version: string;
	    bytes: number;
	    update: boolean;
	
	    static createFrom(source: any = {}) {
	        return new InstalledApp(source);
	    }
	
	    constructor(source: any = {}) {
	        if ('string' === typeof source) source = JSON.parse(source);
	        this.key = source["key"];
	        this.canRemove = source["canRemove"];
	        this.summary = source["summary"];
	        this.name = source["name"];
	        this.package = source["package"];
	        this.source = source["source"];
	        this.version = source["version"];
	        this.bytes = source["bytes"];
	        this.update = source["update"];
	    }
	}
	export class AppInventory {
	    apps: InstalledApp[];
	    total: number;
	    count: number;
	    unknown: number;
	    updates: number;
	    partial: boolean;
	
	    static createFrom(source: any = {}) {
	        return new AppInventory(source);
	    }
	
	    constructor(source: any = {}) {
	        if ('string' === typeof source) source = JSON.parse(source);
	        this.apps = this.convertValues(source["apps"], InstalledApp);
	        this.total = source["total"];
	        this.count = source["count"];
	        this.unknown = source["unknown"];
	        this.updates = source["updates"];
	        this.partial = source["partial"];
	    }
	
		convertValues(a: any, classs: any, asMap: boolean = false): any {
		    if (!a) {
		        return a;
		    }
		    if (a.slice && a.map) {
		        return (a as any[]).map(elem => this.convertValues(elem, classs));
		    } else if ("object" === typeof a) {
		        if (asMap) {
		            for (const key of Object.keys(a)) {
		                a[key] = new classs(a[key]);
		            }
		            return a;
		        }
		        return new classs(a);
		    }
		    return a;
		}
	}
	export class AppJob {
	    key: string;
	    verb: string;
	    name: string;
	    step: string;
	    done: number;
	    total: number;
	
	    static createFrom(source: any = {}) {
	        return new AppJob(source);
	    }
	
	    constructor(source: any = {}) {
	        if ('string' === typeof source) source = JSON.parse(source);
	        this.key = source["key"];
	        this.verb = source["verb"];
	        this.name = source["name"];
	        this.step = source["step"];
	        this.done = source["done"];
	        this.total = source["total"];
	    }
	}
	export class AppUse {
	    key: string;
	    data: number;
	    cache: number;
	
	    static createFrom(source: any = {}) {
	        return new AppUse(source);
	    }
	
	    constructor(source: any = {}) {
	        if ('string' === typeof source) source = JSON.parse(source);
	        this.key = source["key"];
	        this.data = source["data"];
	        this.cache = source["cache"];
	    }
	}
	export class Finding {
	    level: string;
	    text: string;
	
	    static createFrom(source: any = {}) {
	        return new Finding(source);
	    }
	
	    constructor(source: any = {}) {
	        if ('string' === typeof source) source = JSON.parse(source);
	        this.level = source["level"];
	        this.text = source["text"];
	    }
	}
	export class Owner {
	    pid: number;
	    startTime: number;
	    name: string;
	
	    static createFrom(source: any = {}) {
	        return new Owner(source);
	    }
	
	    constructor(source: any = {}) {
	        if ('string' === typeof source) source = JSON.parse(source);
	        this.pid = source["pid"];
	        this.startTime = source["startTime"];
	        this.name = source["name"];
	    }
	}
	export class Connection {
	    protocol: string;
	    local: string;
	    remote: string;
	    state: string;
	    owner?: Owner;
	    reach: string;
	    findings: Finding[];
	
	    static createFrom(source: any = {}) {
	        return new Connection(source);
	    }
	
	    constructor(source: any = {}) {
	        if ('string' === typeof source) source = JSON.parse(source);
	        this.protocol = source["protocol"];
	        this.local = source["local"];
	        this.remote = source["remote"];
	        this.state = source["state"];
	        this.owner = this.convertValues(source["owner"], Owner);
	        this.reach = source["reach"];
	        this.findings = this.convertValues(source["findings"], Finding);
	    }
	
		convertValues(a: any, classs: any, asMap: boolean = false): any {
		    if (!a) {
		        return a;
		    }
		    if (a.slice && a.map) {
		        return (a as any[]).map(elem => this.convertValues(elem, classs));
		    } else if ("object" === typeof a) {
		        if (asMap) {
		            for (const key of Object.keys(a)) {
		                a[key] = new classs(a[key]);
		            }
		            return a;
		        }
		        return new classs(a);
		    }
		    return a;
		}
	}
	export class ConnectionDetail {
	    exe: string;
	    command: string;
	    package: string;
	    user: string;
	    parents: string[];
	    started: number;
	    changed: number;
	
	    static createFrom(source: any = {}) {
	        return new ConnectionDetail(source);
	    }
	
	    constructor(source: any = {}) {
	        if ('string' === typeof source) source = JSON.parse(source);
	        this.exe = source["exe"];
	        this.command = source["command"];
	        this.package = source["package"];
	        this.user = source["user"];
	        this.parents = source["parents"];
	        this.started = source["started"];
	        this.changed = source["changed"];
	    }
	}
	export class CpuCache {
	    level: string;
	    size: string;
	
	    static createFrom(source: any = {}) {
	        return new CpuCache(source);
	    }
	
	    constructor(source: any = {}) {
	        if ('string' === typeof source) source = JSON.parse(source);
	        this.level = source["level"];
	        this.size = source["size"];
	    }
	}
	export class CpuCore {
	    index: number;
	    usage: number;
	    freqMhz?: number;
	    kind?: string;
	
	    static createFrom(source: any = {}) {
	        return new CpuCore(source);
	    }
	
	    constructor(source: any = {}) {
	        if ('string' === typeof source) source = JSON.parse(source);
	        this.index = source["index"];
	        this.usage = source["usage"];
	        this.freqMhz = source["freqMhz"];
	        this.kind = source["kind"];
	    }
	}
	export class Pressure {
	    some10: number;
	    some60: number;
	    some300: number;
	    full10?: number;
	    full60?: number;
	    full300?: number;
	
	    static createFrom(source: any = {}) {
	        return new Pressure(source);
	    }
	
	    constructor(source: any = {}) {
	        if ('string' === typeof source) source = JSON.parse(source);
	        this.some10 = source["some10"];
	        this.some60 = source["some60"];
	        this.some300 = source["some300"];
	        this.full10 = source["full10"];
	        this.full60 = source["full60"];
	        this.full300 = source["full300"];
	    }
	}
	export class CpuInfo {
	    usage: number;
	    user: number;
	    system: number;
	    iowait: number;
	    irq: number;
	    cores: CpuCore[];
	    freqMhz?: number;
	    maxFreqMhz?: number;
	    governor?: string;
	    loadAvg: number[];
	    uptimeSeconds: number;
	    processes: number;
	    threads: number;
	    openFiles?: number;
	    openFilesMax?: number;
	    model: string;
	    sockets: number;
	    physicalCores: number;
	    logicalCpus: number;
	    virtualization?: string;
	    caches: CpuCache[];
	    pressure?: Pressure;
	
	    static createFrom(source: any = {}) {
	        return new CpuInfo(source);
	    }
	
	    constructor(source: any = {}) {
	        if ('string' === typeof source) source = JSON.parse(source);
	        this.usage = source["usage"];
	        this.user = source["user"];
	        this.system = source["system"];
	        this.iowait = source["iowait"];
	        this.irq = source["irq"];
	        this.cores = this.convertValues(source["cores"], CpuCore);
	        this.freqMhz = source["freqMhz"];
	        this.maxFreqMhz = source["maxFreqMhz"];
	        this.governor = source["governor"];
	        this.loadAvg = source["loadAvg"];
	        this.uptimeSeconds = source["uptimeSeconds"];
	        this.processes = source["processes"];
	        this.threads = source["threads"];
	        this.openFiles = source["openFiles"];
	        this.openFilesMax = source["openFilesMax"];
	        this.model = source["model"];
	        this.sockets = source["sockets"];
	        this.physicalCores = source["physicalCores"];
	        this.logicalCpus = source["logicalCpus"];
	        this.virtualization = source["virtualization"];
	        this.caches = this.convertValues(source["caches"], CpuCache);
	        this.pressure = this.convertValues(source["pressure"], Pressure);
	    }
	
		convertValues(a: any, classs: any, asMap: boolean = false): any {
		    if (!a) {
		        return a;
		    }
		    if (a.slice && a.map) {
		        return (a as any[]).map(elem => this.convertValues(elem, classs));
		    } else if ("object" === typeof a) {
		        if (asMap) {
		            for (const key of Object.keys(a)) {
		                a[key] = new classs(a[key]);
		            }
		            return a;
		        }
		        return new classs(a);
		    }
		    return a;
		}
	}
	
	export class DiskJob {
	    operation: string;
	    progress: number;
	    known: boolean;
	
	    static createFrom(source: any = {}) {
	        return new DiskJob(source);
	    }
	
	    constructor(source: any = {}) {
	        if ('string' === typeof source) source = JSON.parse(source);
	        this.operation = source["operation"];
	        this.progress = source["progress"];
	        this.known = source["known"];
	    }
	}
	export class Region {
	    id: string;
	    device: string;
	    kind: string;
	    offset: number;
	    size: number;
	    uuid: string;
	    label: string;
	    letter: string;
	    fs: string;
	    used: number;
	    available: number;
	    mounts: string[];
	    system: boolean;
	    min: number;
	    max: number;
	    fixed: string;
	    offline: boolean;
	    canCheck: boolean;
	
	    static createFrom(source: any = {}) {
	        return new Region(source);
	    }
	
	    constructor(source: any = {}) {
	        if ('string' === typeof source) source = JSON.parse(source);
	        this.id = source["id"];
	        this.device = source["device"];
	        this.kind = source["kind"];
	        this.offset = source["offset"];
	        this.size = source["size"];
	        this.uuid = source["uuid"];
	        this.label = source["label"];
	        this.letter = source["letter"];
	        this.fs = source["fs"];
	        this.used = source["used"];
	        this.available = source["available"];
	        this.mounts = source["mounts"];
	        this.system = source["system"];
	        this.min = source["min"];
	        this.max = source["max"];
	        this.fixed = source["fixed"];
	        this.offline = source["offline"];
	        this.canCheck = source["canCheck"];
	    }
	}
	export class Disk {
	    id: string;
	    device: string;
	    name: string;
	    bus: string;
	    size: number;
	    table: string;
	    system: boolean;
	    removable: boolean;
	    canEject: boolean;
	    readOnly: boolean;
	    health: string;
	    regions: Region[];
	    job?: DiskJob;
	
	    static createFrom(source: any = {}) {
	        return new Disk(source);
	    }
	
	    constructor(source: any = {}) {
	        if ('string' === typeof source) source = JSON.parse(source);
	        this.id = source["id"];
	        this.device = source["device"];
	        this.name = source["name"];
	        this.bus = source["bus"];
	        this.size = source["size"];
	        this.table = source["table"];
	        this.system = source["system"];
	        this.removable = source["removable"];
	        this.canEject = source["canEject"];
	        this.readOnly = source["readOnly"];
	        this.health = source["health"];
	        this.regions = this.convertValues(source["regions"], Region);
	        this.job = this.convertValues(source["job"], DiskJob);
	    }
	
		convertValues(a: any, classs: any, asMap: boolean = false): any {
		    if (!a) {
		        return a;
		    }
		    if (a.slice && a.map) {
		        return (a as any[]).map(elem => this.convertValues(elem, classs));
		    } else if ("object" === typeof a) {
		        if (asMap) {
		            for (const key of Object.keys(a)) {
		                a[key] = new classs(a[key]);
		            }
		            return a;
		        }
		        return new classs(a);
		    }
		    return a;
		}
	}
	export class DiskChange {
	    action: string;
	    disk: string;
	    id: string;
	    uuid: string;
	    offset: number;
	    size: number;
	    target: number;
	    name: string;
	    letter: string;
	    fs: string;
	
	    static createFrom(source: any = {}) {
	        return new DiskChange(source);
	    }
	
	    constructor(source: any = {}) {
	        if ('string' === typeof source) source = JSON.parse(source);
	        this.action = source["action"];
	        this.disk = source["disk"];
	        this.id = source["id"];
	        this.uuid = source["uuid"];
	        this.offset = source["offset"];
	        this.size = source["size"];
	        this.target = source["target"];
	        this.name = source["name"];
	        this.letter = source["letter"];
	        this.fs = source["fs"];
	    }
	}
	export class DiskMount {
	    path: string;
	    fs: string;
	    used: number;
	    total: number;
	    system: boolean;
	
	    static createFrom(source: any = {}) {
	        return new DiskMount(source);
	    }
	
	    constructor(source: any = {}) {
	        if ('string' === typeof source) source = JSON.parse(source);
	        this.path = source["path"];
	        this.fs = source["fs"];
	        this.used = source["used"];
	        this.total = source["total"];
	        this.system = source["system"];
	    }
	}
	export class DiskInfo {
	    name: string;
	    model?: string;
	    kind: string;
	    capacity: number;
	    readRate: number;
	    writeRate: number;
	    readIops: number;
	    writeIops: number;
	    activePercent: number;
	    responseMs?: number;
	    readTotal: number;
	    writeTotal: number;
	    mounts: DiskMount[];
	
	    static createFrom(source: any = {}) {
	        return new DiskInfo(source);
	    }
	
	    constructor(source: any = {}) {
	        if ('string' === typeof source) source = JSON.parse(source);
	        this.name = source["name"];
	        this.model = source["model"];
	        this.kind = source["kind"];
	        this.capacity = source["capacity"];
	        this.readRate = source["readRate"];
	        this.writeRate = source["writeRate"];
	        this.readIops = source["readIops"];
	        this.writeIops = source["writeIops"];
	        this.activePercent = source["activePercent"];
	        this.responseMs = source["responseMs"];
	        this.readTotal = source["readTotal"];
	        this.writeTotal = source["writeTotal"];
	        this.mounts = this.convertValues(source["mounts"], DiskMount);
	    }
	
		convertValues(a: any, classs: any, asMap: boolean = false): any {
		    if (!a) {
		        return a;
		    }
		    if (a.slice && a.map) {
		        return (a as any[]).map(elem => this.convertValues(elem, classs));
		    } else if ("object" === typeof a) {
		        if (asMap) {
		            for (const key of Object.keys(a)) {
		                a[key] = new classs(a[key]);
		            }
		            return a;
		        }
		        return new classs(a);
		    }
		    return a;
		}
	}
	
	
	export class DiskReport {
	    disks: Disk[];
	    filesystems: string[];
	    letters: string[];
	
	    static createFrom(source: any = {}) {
	        return new DiskReport(source);
	    }
	
	    constructor(source: any = {}) {
	        if ('string' === typeof source) source = JSON.parse(source);
	        this.disks = this.convertValues(source["disks"], Disk);
	        this.filesystems = source["filesystems"];
	        this.letters = source["letters"];
	    }
	
		convertValues(a: any, classs: any, asMap: boolean = false): any {
		    if (!a) {
		        return a;
		    }
		    if (a.slice && a.map) {
		        return (a as any[]).map(elem => this.convertValues(elem, classs));
		    } else if ("object" === typeof a) {
		        if (asMap) {
		            for (const key of Object.keys(a)) {
		                a[key] = new classs(a[key]);
		            }
		            return a;
		        }
		        return new classs(a);
		    }
		    return a;
		}
	}
	export class EnergyInfo {
	    source: string;
	    batteryPercent?: number;
	    batteryStatus?: string;
	    batteryPower?: number;
	    batteryEnergyNow?: number;
	    batteryEnergyFull?: number;
	    batteryEnergyDesign?: number;
	    timeToEmptySeconds?: number;
	    cycleCount?: number;
	    packagePower?: number;
	    limits: Record<string, string>;
	
	    static createFrom(source: any = {}) {
	        return new EnergyInfo(source);
	    }
	
	    constructor(source: any = {}) {
	        if ('string' === typeof source) source = JSON.parse(source);
	        this.source = source["source"];
	        this.batteryPercent = source["batteryPercent"];
	        this.batteryStatus = source["batteryStatus"];
	        this.batteryPower = source["batteryPower"];
	        this.batteryEnergyNow = source["batteryEnergyNow"];
	        this.batteryEnergyFull = source["batteryEnergyFull"];
	        this.batteryEnergyDesign = source["batteryEnergyDesign"];
	        this.timeToEmptySeconds = source["timeToEmptySeconds"];
	        this.cycleCount = source["cycleCount"];
	        this.packagePower = source["packagePower"];
	        this.limits = source["limits"];
	    }
	}
	
	export class FolderItem {
	    name: string;
	    directory: boolean;
	    bytes: number;
	    files: number;
	    skipped: number;
	    modified: number;
	    canTrash: boolean;
	
	    static createFrom(source: any = {}) {
	        return new FolderItem(source);
	    }
	
	    constructor(source: any = {}) {
	        if ('string' === typeof source) source = JSON.parse(source);
	        this.name = source["name"];
	        this.directory = source["directory"];
	        this.bytes = source["bytes"];
	        this.files = source["files"];
	        this.skipped = source["skipped"];
	        this.modified = source["modified"];
	        this.canTrash = source["canTrash"];
	    }
	}
	export class LargeFile {
	    path: string;
	    bytes: number;
	    modified: number;
	    canTrash: boolean;
	
	    static createFrom(source: any = {}) {
	        return new LargeFile(source);
	    }
	
	    constructor(source: any = {}) {
	        if ('string' === typeof source) source = JSON.parse(source);
	        this.path = source["path"];
	        this.bytes = source["bytes"];
	        this.modified = source["modified"];
	        this.canTrash = source["canTrash"];
	    }
	}
	export class FolderReport {
	    path: string;
	    root: string;
	    items: FolderItem[];
	    entries: number;
	    skipped: number;
	    files: number;
	    bytes: number;
	    largest: LargeFile[];
	    volume: number;
	    seconds: number;
	
	    static createFrom(source: any = {}) {
	        return new FolderReport(source);
	    }
	
	    constructor(source: any = {}) {
	        if ('string' === typeof source) source = JSON.parse(source);
	        this.path = source["path"];
	        this.root = source["root"];
	        this.items = this.convertValues(source["items"], FolderItem);
	        this.entries = source["entries"];
	        this.skipped = source["skipped"];
	        this.files = source["files"];
	        this.bytes = source["bytes"];
	        this.largest = this.convertValues(source["largest"], LargeFile);
	        this.volume = source["volume"];
	        this.seconds = source["seconds"];
	    }
	
		convertValues(a: any, classs: any, asMap: boolean = false): any {
		    if (!a) {
		        return a;
		    }
		    if (a.slice && a.map) {
		        return (a as any[]).map(elem => this.convertValues(elem, classs));
		    } else if ("object" === typeof a) {
		        if (asMap) {
		            for (const key of Object.keys(a)) {
		                a[key] = new classs(a[key]);
		            }
		            return a;
		        }
		        return new classs(a);
		    }
		    return a;
		}
	}
	export class TaskReading {
	    pid: number;
	    name: string;
	    cpu: number;
	    memory: number;
	    disk?: number;
	    threads: number;
	
	    static createFrom(source: any = {}) {
	        return new TaskReading(source);
	    }
	
	    constructor(source: any = {}) {
	        if ('string' === typeof source) source = JSON.parse(source);
	        this.pid = source["pid"];
	        this.name = source["name"];
	        this.cpu = source["cpu"];
	        this.memory = source["memory"];
	        this.disk = source["disk"];
	        this.threads = source["threads"];
	    }
	}
	export class Reading {
	    time: number;
	    cpu: number;
	    memory: number;
	    disk: number;
	    network: number;
	    gpu?: number;
	    temperature?: number;
	    battery?: number;
	    processes: number;
	
	    static createFrom(source: any = {}) {
	        return new Reading(source);
	    }
	
	    constructor(source: any = {}) {
	        if ('string' === typeof source) source = JSON.parse(source);
	        this.time = source["time"];
	        this.cpu = source["cpu"];
	        this.memory = source["memory"];
	        this.disk = source["disk"];
	        this.network = source["network"];
	        this.gpu = source["gpu"];
	        this.temperature = source["temperature"];
	        this.battery = source["battery"];
	        this.processes = source["processes"];
	    }
	}
	export class Frame {
	    reading: Reading;
	    tasks: TaskReading[];
	
	    static createFrom(source: any = {}) {
	        return new Frame(source);
	    }
	
	    constructor(source: any = {}) {
	        if ('string' === typeof source) source = JSON.parse(source);
	        this.reading = this.convertValues(source["reading"], Reading);
	        this.tasks = this.convertValues(source["tasks"], TaskReading);
	    }
	
		convertValues(a: any, classs: any, asMap: boolean = false): any {
		    if (!a) {
		        return a;
		    }
		    if (a.slice && a.map) {
		        return (a as any[]).map(elem => this.convertValues(elem, classs));
		    } else if ("object" === typeof a) {
		        if (asMap) {
		            for (const key of Object.keys(a)) {
		                a[key] = new classs(a[key]);
		            }
		            return a;
		        }
		        return new classs(a);
		    }
		    return a;
		}
	}
	export class GpuInfo {
	    index: number;
	    name: string;
	    vendor: string;
	    usage?: number;
	    memoryUsage?: number;
	    encoder?: number;
	    decoder?: number;
	    memoryUsed?: number;
	    memoryTotal?: number;
	    temperature?: number;
	    power?: number;
	    powerLimit?: number;
	    clockMhz?: number;
	    memoryClockMhz?: number;
	    driver?: string;
	    pstate?: string;
	    limits: Record<string, string>;
	
	    static createFrom(source: any = {}) {
	        return new GpuInfo(source);
	    }
	
	    constructor(source: any = {}) {
	        if ('string' === typeof source) source = JSON.parse(source);
	        this.index = source["index"];
	        this.name = source["name"];
	        this.vendor = source["vendor"];
	        this.usage = source["usage"];
	        this.memoryUsage = source["memoryUsage"];
	        this.encoder = source["encoder"];
	        this.decoder = source["decoder"];
	        this.memoryUsed = source["memoryUsed"];
	        this.memoryTotal = source["memoryTotal"];
	        this.temperature = source["temperature"];
	        this.power = source["power"];
	        this.powerLimit = source["powerLimit"];
	        this.clockMhz = source["clockMhz"];
	        this.memoryClockMhz = source["memoryClockMhz"];
	        this.driver = source["driver"];
	        this.pstate = source["pstate"];
	        this.limits = source["limits"];
	    }
	}
	export class HistoryEvent {
	    time: number;
	    kind: string;
	    label: string;
	
	    static createFrom(source: any = {}) {
	        return new HistoryEvent(source);
	    }
	
	    constructor(source: any = {}) {
	        if ('string' === typeof source) source = JSON.parse(source);
	        this.time = source["time"];
	        this.kind = source["kind"];
	        this.label = source["label"];
	    }
	}
	export class HourPeak {
	    time: number;
	    value: number;
	
	    static createFrom(source: any = {}) {
	        return new HourPeak(source);
	    }
	
	    constructor(source: any = {}) {
	        if ('string' === typeof source) source = JSON.parse(source);
	        this.time = source["time"];
	        this.value = source["value"];
	    }
	}
	
	
	export class LaunchChoice {
	    name: string;
	    command: string;
	
	    static createFrom(source: any = {}) {
	        return new LaunchChoice(source);
	    }
	
	    constructor(source: any = {}) {
	        if ('string' === typeof source) source = JSON.parse(source);
	        this.name = source["name"];
	        this.command = source["command"];
	    }
	}
	export class MemoryInfo {
	    total: number;
	    used: number;
	    available: number;
	    free: number;
	    buffers: number;
	    cached: number;
	    shared: number;
	    dirty: number;
	    mapped: number;
	    committed: number;
	    commitLimit: number;
	    swapTotal: number;
	    swapUsed: number;
	    swapCached: number;
	    zswap?: number;
	    pressure?: Pressure;
	    limits: Record<string, string>;
	
	    static createFrom(source: any = {}) {
	        return new MemoryInfo(source);
	    }
	
	    constructor(source: any = {}) {
	        if ('string' === typeof source) source = JSON.parse(source);
	        this.total = source["total"];
	        this.used = source["used"];
	        this.available = source["available"];
	        this.free = source["free"];
	        this.buffers = source["buffers"];
	        this.cached = source["cached"];
	        this.shared = source["shared"];
	        this.dirty = source["dirty"];
	        this.mapped = source["mapped"];
	        this.committed = source["committed"];
	        this.commitLimit = source["commitLimit"];
	        this.swapTotal = source["swapTotal"];
	        this.swapUsed = source["swapUsed"];
	        this.swapCached = source["swapCached"];
	        this.zswap = source["zswap"];
	        this.pressure = this.convertValues(source["pressure"], Pressure);
	        this.limits = source["limits"];
	    }
	
		convertValues(a: any, classs: any, asMap: boolean = false): any {
		    if (!a) {
		        return a;
		    }
		    if (a.slice && a.map) {
		        return (a as any[]).map(elem => this.convertValues(elem, classs));
		    } else if ("object" === typeof a) {
		        if (asMap) {
		            for (const key of Object.keys(a)) {
		                a[key] = new classs(a[key]);
		            }
		            return a;
		        }
		        return new classs(a);
		    }
		    return a;
		}
	}
	export class NetworkInfo {
	    name: string;
	    kind: string;
	    state: string;
	    rxRate: number;
	    txRate: number;
	    rxTotal: number;
	    txTotal: number;
	    ipv4: string[];
	    ipv6: string[];
	    mac?: string;
	    mtu?: number;
	    speedMbps?: number;
	    ssid?: string;
	    signal?: number;
	    frequencyMhz?: number;
	    driver?: string;
	
	    static createFrom(source: any = {}) {
	        return new NetworkInfo(source);
	    }
	
	    constructor(source: any = {}) {
	        if ('string' === typeof source) source = JSON.parse(source);
	        this.name = source["name"];
	        this.kind = source["kind"];
	        this.state = source["state"];
	        this.rxRate = source["rxRate"];
	        this.txRate = source["txRate"];
	        this.rxTotal = source["rxTotal"];
	        this.txTotal = source["txTotal"];
	        this.ipv4 = source["ipv4"];
	        this.ipv6 = source["ipv6"];
	        this.mac = source["mac"];
	        this.mtu = source["mtu"];
	        this.speedMbps = source["speedMbps"];
	        this.ssid = source["ssid"];
	        this.signal = source["signal"];
	        this.frequencyMhz = source["frequencyMhz"];
	        this.driver = source["driver"];
	    }
	}
	
	export class PackageStatus {
	    id: string;
	    installed: boolean;
	    version: string;
	    latest: string;
	    channel: string;
	    update: boolean;
	    packaged: boolean;
	
	    static createFrom(source: any = {}) {
	        return new PackageStatus(source);
	    }
	
	    constructor(source: any = {}) {
	        if ('string' === typeof source) source = JSON.parse(source);
	        this.id = source["id"];
	        this.installed = source["installed"];
	        this.version = source["version"];
	        this.latest = source["latest"];
	        this.channel = source["channel"];
	        this.update = source["update"];
	        this.packaged = source["packaged"];
	    }
	}
	export class PowerReport {
	    active_profile: string;
	    profiles: string[];
	    charge_limit: number;
	    charge_limit_supported: boolean;
	    aspm: string;
	    aspm_supported: boolean;
	    graphics: string;
	
	    static createFrom(source: any = {}) {
	        return new PowerReport(source);
	    }
	
	    constructor(source: any = {}) {
	        if ('string' === typeof source) source = JSON.parse(source);
	        this.active_profile = source["active_profile"];
	        this.profiles = source["profiles"];
	        this.charge_limit = source["charge_limit"];
	        this.charge_limit_supported = source["charge_limit_supported"];
	        this.aspm = source["aspm"];
	        this.aspm_supported = source["aspm_supported"];
	        this.graphics = source["graphics"];
	    }
	}
	
	export class ProcessInfo {
	    pid: number;
	    parentPid?: number;
	    startTime: number;
	    startedAt: number;
	    name: string;
	    exe?: string;
	    command: string;
	    cwd?: string;
	    user: string;
	    uid: number;
	    state: string;
	    kernelThread: boolean;
	    unit?: string;
	    cpu: number;
	    cpuUser: number;
	    cpuSystem: number;
	    memory: number;
	    memoryKind: string;
	    rss: number;
	    rssAnon?: number;
	    rssFile?: number;
	    rssShmem?: number;
	    swap?: number;
	    virtual: number;
	    diskRead?: number;
	    diskWrite?: number;
	    diskReadTotal?: number;
	    diskWriteTotal?: number;
	    gpu?: number;
	    gpuMemory?: number;
	    gpuIndex?: number;
	    connections?: number;
	    energy: string;
	    energyScore: number;
	    threads: number;
	    fds?: number;
	    nice: number;
	    priority: number;
	    ctxSwitches?: number;
	    oomScore?: number;
	    lastCpu?: number;
	    windows: WindowRef[];
	
	    static createFrom(source: any = {}) {
	        return new ProcessInfo(source);
	    }
	
	    constructor(source: any = {}) {
	        if ('string' === typeof source) source = JSON.parse(source);
	        this.pid = source["pid"];
	        this.parentPid = source["parentPid"];
	        this.startTime = source["startTime"];
	        this.startedAt = source["startedAt"];
	        this.name = source["name"];
	        this.exe = source["exe"];
	        this.command = source["command"];
	        this.cwd = source["cwd"];
	        this.user = source["user"];
	        this.uid = source["uid"];
	        this.state = source["state"];
	        this.kernelThread = source["kernelThread"];
	        this.unit = source["unit"];
	        this.cpu = source["cpu"];
	        this.cpuUser = source["cpuUser"];
	        this.cpuSystem = source["cpuSystem"];
	        this.memory = source["memory"];
	        this.memoryKind = source["memoryKind"];
	        this.rss = source["rss"];
	        this.rssAnon = source["rssAnon"];
	        this.rssFile = source["rssFile"];
	        this.rssShmem = source["rssShmem"];
	        this.swap = source["swap"];
	        this.virtual = source["virtual"];
	        this.diskRead = source["diskRead"];
	        this.diskWrite = source["diskWrite"];
	        this.diskReadTotal = source["diskReadTotal"];
	        this.diskWriteTotal = source["diskWriteTotal"];
	        this.gpu = source["gpu"];
	        this.gpuMemory = source["gpuMemory"];
	        this.gpuIndex = source["gpuIndex"];
	        this.connections = source["connections"];
	        this.energy = source["energy"];
	        this.energyScore = source["energyScore"];
	        this.threads = source["threads"];
	        this.fds = source["fds"];
	        this.nice = source["nice"];
	        this.priority = source["priority"];
	        this.ctxSwitches = source["ctxSwitches"];
	        this.oomScore = source["oomScore"];
	        this.lastCpu = source["lastCpu"];
	        this.windows = this.convertValues(source["windows"], WindowRef);
	    }
	
		convertValues(a: any, classs: any, asMap: boolean = false): any {
		    if (!a) {
		        return a;
		    }
		    if (a.slice && a.map) {
		        return (a as any[]).map(elem => this.convertValues(elem, classs));
		    } else if ("object" === typeof a) {
		        if (asMap) {
		            for (const key of Object.keys(a)) {
		                a[key] = new classs(a[key]);
		            }
		            return a;
		        }
		        return new classs(a);
		    }
		    return a;
		}
	}
	export class WindowRef {
	    id: string;
	    title: string;
	    appId: string;
	    workspace: string;
	    output: string;
	    focused: boolean;
	
	    static createFrom(source: any = {}) {
	        return new WindowRef(source);
	    }
	
	    constructor(source: any = {}) {
	        if ('string' === typeof source) source = JSON.parse(source);
	        this.id = source["id"];
	        this.title = source["title"];
	        this.appId = source["appId"];
	        this.workspace = source["workspace"];
	        this.output = source["output"];
	        this.focused = source["focused"];
	    }
	}
	export class ProcessGroup {
	    key: string;
	    category: string;
	    name: string;
	    subtitle: string;
	    iconKey?: string;
	    unit?: string;
	    leaderPid: number;
	    instances: number;
	    windows: WindowRef[];
	    state: string;
	    cpu: number;
	    memory: number;
	    memoryKind: string;
	    diskRead?: number;
	    diskWrite?: number;
	    gpu?: number;
	    gpuMemory?: number;
	    connections?: number;
	    energy: string;
	    energyScore: number;
	    threads: number;
	    members: ProcessInfo[];
	
	    static createFrom(source: any = {}) {
	        return new ProcessGroup(source);
	    }
	
	    constructor(source: any = {}) {
	        if ('string' === typeof source) source = JSON.parse(source);
	        this.key = source["key"];
	        this.category = source["category"];
	        this.name = source["name"];
	        this.subtitle = source["subtitle"];
	        this.iconKey = source["iconKey"];
	        this.unit = source["unit"];
	        this.leaderPid = source["leaderPid"];
	        this.instances = source["instances"];
	        this.windows = this.convertValues(source["windows"], WindowRef);
	        this.state = source["state"];
	        this.cpu = source["cpu"];
	        this.memory = source["memory"];
	        this.memoryKind = source["memoryKind"];
	        this.diskRead = source["diskRead"];
	        this.diskWrite = source["diskWrite"];
	        this.gpu = source["gpu"];
	        this.gpuMemory = source["gpuMemory"];
	        this.connections = source["connections"];
	        this.energy = source["energy"];
	        this.energyScore = source["energyScore"];
	        this.threads = source["threads"];
	        this.members = this.convertValues(source["members"], ProcessInfo);
	    }
	
		convertValues(a: any, classs: any, asMap: boolean = false): any {
		    if (!a) {
		        return a;
		    }
		    if (a.slice && a.map) {
		        return (a as any[]).map(elem => this.convertValues(elem, classs));
		    } else if ("object" === typeof a) {
		        if (asMap) {
		            for (const key of Object.keys(a)) {
		                a[key] = new classs(a[key]);
		            }
		            return a;
		        }
		        return new classs(a);
		    }
		    return a;
		}
	}
	
	
	
	export class Service {
	    unit: string;
	    description: string;
	    active: string;
	    sub: string;
	
	    static createFrom(source: any = {}) {
	        return new Service(source);
	    }
	
	    constructor(source: any = {}) {
	        if ('string' === typeof source) source = JSON.parse(source);
	        this.unit = source["unit"];
	        this.description = source["description"];
	        this.active = source["active"];
	        this.sub = source["sub"];
	    }
	}
	export class SystemInfo {
	    hostname: string;
	    os: string;
	    kernel: string;
	    cpuModel: string;
	    logicalCpus: number;
	    physicalCores: number;
	
	    static createFrom(source: any = {}) {
	        return new SystemInfo(source);
	    }
	
	    constructor(source: any = {}) {
	        if ('string' === typeof source) source = JSON.parse(source);
	        this.hostname = source["hostname"];
	        this.os = source["os"];
	        this.kernel = source["kernel"];
	        this.cpuModel = source["cpuModel"];
	        this.logicalCpus = source["logicalCpus"];
	        this.physicalCores = source["physicalCores"];
	    }
	}
	export class ThermalSensor {
	    id: string;
	    chip: string;
	    label: string;
	    temperature: number;
	    max?: number;
	    critical?: number;
	
	    static createFrom(source: any = {}) {
	        return new ThermalSensor(source);
	    }
	
	    constructor(source: any = {}) {
	        if ('string' === typeof source) source = JSON.parse(source);
	        this.id = source["id"];
	        this.chip = source["chip"];
	        this.label = source["label"];
	        this.temperature = source["temperature"];
	        this.max = source["max"];
	        this.critical = source["critical"];
	    }
	}
	export class ThermalInfo {
	    hotspot?: ThermalSensor;
	    sensors: ThermalSensor[];
	
	    static createFrom(source: any = {}) {
	        return new ThermalInfo(source);
	    }
	
	    constructor(source: any = {}) {
	        if ('string' === typeof source) source = JSON.parse(source);
	        this.hotspot = this.convertValues(source["hotspot"], ThermalSensor);
	        this.sensors = this.convertValues(source["sensors"], ThermalSensor);
	    }
	
		convertValues(a: any, classs: any, asMap: boolean = false): any {
		    if (!a) {
		        return a;
		    }
		    if (a.slice && a.map) {
		        return (a as any[]).map(elem => this.convertValues(elem, classs));
		    } else if ("object" === typeof a) {
		        if (asMap) {
		            for (const key of Object.keys(a)) {
		                a[key] = new classs(a[key]);
		            }
		            return a;
		        }
		        return new classs(a);
		    }
		    return a;
		}
	}
	export class Snapshot {
	    timestampMs: number;
	    sampleMs: number;
	    accent: string;
	    windowsSource: string;
	    selfPid: number;
	    cpu: CpuInfo;
	    memory: MemoryInfo;
	    disks: DiskInfo[];
	    networks: NetworkInfo[];
	    gpus: GpuInfo[];
	    energy: EnergyInfo;
	    thermal: ThermalInfo;
	    processCount: number;
	    groups: ProcessGroup[];
	    system: SystemInfo;
	    limits: Record<string, string>;
	
	    static createFrom(source: any = {}) {
	        return new Snapshot(source);
	    }
	
	    constructor(source: any = {}) {
	        if ('string' === typeof source) source = JSON.parse(source);
	        this.timestampMs = source["timestampMs"];
	        this.sampleMs = source["sampleMs"];
	        this.accent = source["accent"];
	        this.windowsSource = source["windowsSource"];
	        this.selfPid = source["selfPid"];
	        this.cpu = this.convertValues(source["cpu"], CpuInfo);
	        this.memory = this.convertValues(source["memory"], MemoryInfo);
	        this.disks = this.convertValues(source["disks"], DiskInfo);
	        this.networks = this.convertValues(source["networks"], NetworkInfo);
	        this.gpus = this.convertValues(source["gpus"], GpuInfo);
	        this.energy = this.convertValues(source["energy"], EnergyInfo);
	        this.thermal = this.convertValues(source["thermal"], ThermalInfo);
	        this.processCount = source["processCount"];
	        this.groups = this.convertValues(source["groups"], ProcessGroup);
	        this.system = this.convertValues(source["system"], SystemInfo);
	        this.limits = source["limits"];
	    }
	
		convertValues(a: any, classs: any, asMap: boolean = false): any {
		    if (!a) {
		        return a;
		    }
		    if (a.slice && a.map) {
		        return (a as any[]).map(elem => this.convertValues(elem, classs));
		    } else if ("object" === typeof a) {
		        if (asMap) {
		            for (const key of Object.keys(a)) {
		                a[key] = new classs(a[key]);
		            }
		            return a;
		        }
		        return new classs(a);
		    }
		    return a;
		}
	}
	export class StartupEntry {
	    file: string;
	    name: string;
	    source: string;
	    enabled: boolean;
	    foreign: boolean;
	
	    static createFrom(source: any = {}) {
	        return new StartupEntry(source);
	    }
	
	    constructor(source: any = {}) {
	        if ('string' === typeof source) source = JSON.parse(source);
	        this.file = source["file"];
	        this.name = source["name"];
	        this.source = source["source"];
	        this.enabled = source["enabled"];
	        this.foreign = source["foreign"];
	    }
	}
	export class Variable {
	    key: string;
	    value: string;
	
	    static createFrom(source: any = {}) {
	        return new Variable(source);
	    }
	
	    constructor(source: any = {}) {
	        if ('string' === typeof source) source = JSON.parse(source);
	        this.key = source["key"];
	        this.value = source["value"];
	    }
	}
	export class StartupReport {
	    editable: boolean;
	    commands: string[];
	    variables: Variable[];
	    entries: StartupEntry[];
	
	    static createFrom(source: any = {}) {
	        return new StartupReport(source);
	    }
	
	    constructor(source: any = {}) {
	        if ('string' === typeof source) source = JSON.parse(source);
	        this.editable = source["editable"];
	        this.commands = source["commands"];
	        this.variables = this.convertValues(source["variables"], Variable);
	        this.entries = this.convertValues(source["entries"], StartupEntry);
	    }
	
		convertValues(a: any, classs: any, asMap: boolean = false): any {
		    if (!a) {
		        return a;
		    }
		    if (a.slice && a.map) {
		        return (a as any[]).map(elem => this.convertValues(elem, classs));
		    } else if ("object" === typeof a) {
		        if (asMap) {
		            for (const key of Object.keys(a)) {
		                a[key] = new classs(a[key]);
		            }
		            return a;
		        }
		        return new classs(a);
		    }
		    return a;
		}
	}
	
	
	
	
	export class Timeline {
	    recording: boolean;
	    points: Reading[];
	    events: HistoryEvent[];
	
	    static createFrom(source: any = {}) {
	        return new Timeline(source);
	    }
	
	    constructor(source: any = {}) {
	        if ('string' === typeof source) source = JSON.parse(source);
	        this.recording = source["recording"];
	        this.points = this.convertValues(source["points"], Reading);
	        this.events = this.convertValues(source["events"], HistoryEvent);
	    }
	
		convertValues(a: any, classs: any, asMap: boolean = false): any {
		    if (!a) {
		        return a;
		    }
		    if (a.slice && a.map) {
		        return (a as any[]).map(elem => this.convertValues(elem, classs));
		    } else if ("object" === typeof a) {
		        if (asMap) {
		            for (const key of Object.keys(a)) {
		                a[key] = new classs(a[key]);
		            }
		            return a;
		        }
		        return new classs(a);
		    }
		    return a;
		}
	}
	export class TrashReport {
	    bytes: number;
	    items: number;
	
	    static createFrom(source: any = {}) {
	        return new TrashReport(source);
	    }
	
	    constructor(source: any = {}) {
	        if ('string' === typeof source) source = JSON.parse(source);
	        this.bytes = source["bytes"];
	        this.items = source["items"];
	    }
	}
	

}

