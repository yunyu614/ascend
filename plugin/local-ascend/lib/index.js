// Ascend · dsh-go 原生插件
//
// 这个插件本身不持有任何特权：它只是调用容器里的 ascend 客户端，
// 把 KernelSU 模块 ascend 的状态和设备信息画到手机界面上。
//
// 找不到客户端时不会报错崩掉，而是在面板里给安装提示。
import { execFile } from 'node:child_process'
import { existsSync } from 'node:fs'
import { homedir } from 'node:os'

export const name = 'local-ascend'

const CANDIDATES = [
  '/usr/local/bin/ascend',
  `${homedir()}/.local/bin/ascend`,
  '/usr/bin/ascend',
]

const CLI = CANDIDATES.find((p) => {
  try { return existsSync(p) } catch { return false }
})

const CACHE_MS = 30_000
let cache = { at: 0, value: null }

function exec(args, timeout = 30_000) {
  return new Promise((resolve) => {
    if (!CLI) return resolve({ ok: false, out: '', err: '没找到 ascend 客户端', missing: true })
    execFile(CLI, args, { timeout, maxBuffer: 1 << 20 }, (err, stdout, stderr) => {
      resolve({ ok: !err, out: String(stdout || ''), err: String(stderr || ''), missing: false })
    })
  })
}

const zh = (locale) => !String(locale || '').startsWith('en')
const L = (locale, cn, en) => (zh(locale) ? cn : en)

// 一条命令把设备信息取回来，比来回连十次省事
const INFO_SCRIPT = [
  'echo "model=$(getprop ro.product.model)"',
  'echo "brand=$(getprop ro.product.brand)"',
  'echo "android=$(getprop ro.build.version.release)"',
  'echo "sdk=$(getprop ro.build.version.sdk)"',
  'echo "kernel=$(uname -r)"',
  'echo "selinux=$(getenforce)"',
  'echo "uptime=$(uptime | sed "s/.*up //;s/,.*//" | tr -s " ")"',
  'echo "data=$(df -h /data 2>/dev/null | tail -1 | tr -s " " | cut -d" " -f3,2,5)"',
].join('\n')

function parseInfo(text) {
  const map = {}
  for (const line of text.split('\n')) {
    const at = line.indexOf('=')
    if (at > 0) map[line.slice(0, at).trim()] = line.slice(at + 1).trim()
  }
  return map
}

async function gather(locale) {
  const status = await exec(['--status'], 5_000)
  const alive = status.ok && status.out.includes('桥正常')

  if (!alive) {
    return {
      alive: false,
      note: CLI ? L(locale, '桥没在跑：KernelSU 模块页点「操作」，或重启手机', 'Bridge is down: tap Action in KernelSU or reboot') : L(locale, '容器里没有 ascend，先装模块', 'ascend not found in this container'),
      rows: [],
      info: {},
      score: '—',
      warn: 0,
      total: 0,
    }
  }

  const [rawInfo, doc] = await Promise.all([
    exec([INFO_SCRIPT], 20_000),
    exec(['doctor', '--json'], 45_000),
  ])

  let parsed = { checks: [], ok: 0, total: 0, warn: 0 }
  const line = doc.out.trim().split('\n').find((l) => l.startsWith('{'))
  if (line) { try { parsed = JSON.parse(line) } catch { /* 保持默认 */ } }

  return {
    alive: true,
    note: (() => {
      const fail = (parsed.checks || []).find((c) => !c.ok && c.level !== 'warn')
      if (fail) return fail.fix || fail.detail || L(locale, '有项异常', 'Something failed')
      if (parsed.warn) return L(locale, `${parsed.warn} 项受 ROM 限制（pm/am 被系统拦截），其余正常`, `${parsed.warn} limited by ROM, rest fine`)
      return L(locale, '全部能力可用', 'All capabilities available')
    })(),
    rows: (parsed.checks || []).map((c) => ({
      title: c.name,
      subtitle: c.detail || '',
      tone: c.ok ? 'good' : (c.level === 'warn' ? 'warn' : 'bad'),
      trailing: c.ok ? L(locale, '通过', 'ok') : (c.level === 'warn' ? L(locale, '受限', 'limited') : L(locale, '异常', 'fail')),
    })),
    info: parseInfo(rawInfo.out),
    score: `${parsed.ok}/${parsed.total}`,
    warn: parsed.warn || 0,
    total: parsed.total || 0,
  }
}

async function cachedGather(locale, force = false) {
  const now = Date.now()
  if (!force && cache.value && now - cache.at < CACHE_MS) return cache.value
  const value = await gather(locale)
  cache = { at: now, value }
  return value
}

function infoItems(info, locale) {
  const items = {}
  if (info.model) items[L(locale, '机型', 'Model')] = `${info.brand ? info.brand + ' ' : ''}${info.model}`
  if (info.android) items[L(locale, '系统', 'Android')] = `Android ${info.android}${info.sdk ? ` (SDK ${info.sdk})` : ''}`
  if (info.kernel) items[L(locale, '内核', 'Kernel')] = String(info.kernel).slice(0, 42)
  if (info.selinux) items['SELinux'] = info.selinux
  if (info.uptime) items[L(locale, '已运行', 'Uptime')] = info.uptime
  if (info.data) items[L(locale, 'data 分区', 'Data')] = info.data
  return items
}

export function apply(ctx) {
  ctx.inject(['dshGo'], (ctx) => {
    // ---- 输入框上方状态条 ----
    ctx.dshGo.strip('link', (scope, emit, caps) => {
      const locale = caps?.locale
      let stop = false
      const tick = async () => {
        const r = await exec(['--status'], 4_000)
        if (stop) return
        const up = r.ok && r.out.includes('桥正常')
        emit({
          text: up
            ? L(locale, 'root ● 通道正常', 'root ● up')
            : L(locale, 'root ○ 通道断开', 'root ○ down'),
          tone: up ? 'good' : 'warn',
        })
      }
      tick()
      const timer = setInterval(tick, 60_000)
      return () => { stop = true; clearInterval(timer) }
    })

    // ---- 主面板 ----
    ctx.dshGo.panel('root', {
      view: (scope, caps) => {
        const locale = caps?.locale
        return {
          type: 'stack',
          title: L(locale, 'Root 通道', 'Root channel'),
          children: [
            {
              type: 'row',
              children: [
                { type: 'metric', label: L(locale, '状态', 'State'), value: { $: 'data.state' }, tone: { $: 'data.stateTone' } },
                { type: 'metric', label: L(locale, '体检', 'Checks'), value: { $: 'data.score' }, caption: { $: 'data.scoreCaption' } },
              ],
            },
            { type: 'keyValue', items: { $: 'data.infoRows' } },
            { type: 'callout', text: { $: 'data.note' }, tone: { $: 'data.noteTone' } },
            { type: 'list', items: { $: 'data.rows' } },
            {
              type: 'actions',
              items: [
                { label: L(locale, '重新体检', 'Recheck'), action: 'refresh', style: 'primary' },
                { label: L(locale, '复制诊断', 'Copy'), action: 'copydiag' },
              ],
            },
          ],
        }
      },
      data: async (scope, emit, caps) => {
        const locale = caps?.locale
        const g = await cachedGather(locale)
        emit({
          state: g.alive ? L(locale, '正常', 'up') : L(locale, '断开', 'down'),
          stateTone: g.alive ? 'good' : 'bad',
          score: g.score,
          scoreCaption: g.total ? `${g.ok ?? ''}${g.warn ? L(locale, ` · ${g.warn} 项受限`, ` · ${g.warn} limited`) : ''}` : '',
          infoRows: infoItems(g.info, locale),
          note: g.note,
          noteTone: g.alive ? (g.warn ? 'warn' : 'good') : 'bad',
          rows: g.rows.slice(0, 12),
        })
        return () => {}
      },
      actions: {
        refresh: async (scope, event) => {
          cache = { at: 0, value: null }
          const g = await cachedGather(event?.locale, true)
          return { toast: g.alive ? L(event?.locale, `体检：${g.score} 项通过`, `Checks: ${g.score}`) : L(event?.locale, '通道没起来', 'Bridge is down'), refresh: true }
        },
        copydiag: async (scope, event) => {
          const g = await cachedGather(event?.locale)
          const lines = [
            `status: ${g.alive ? 'up' : 'down'}`,
            `score: ${g.score}`,
            `cli: ${CLI || 'not found'}`,
            ...Object.entries(g.info).map(([k, v]) => `${k}: ${v}`),
            ...g.rows.map((r) => `- ${r.title}: ${r.trailing} ${r.subtitle}`),
          ]
          return { copy: lines.join('\n').slice(0, 8000), toast: L(event?.locale, '诊断已复制', 'Copied') }
        },
      },
    })

    // ---- 日志面板 ----
    ctx.dshGo.panel('log', {
      view: (scope, caps) => ({
        type: 'stack',
        title: L(caps?.locale, '桥日志', 'Bridge log'),
        children: [
          { type: 'text', text: { $: 'data.head' }, tone: 'muted' },
          { type: 'list', items: { $: 'data.lines' } },
          { type: 'actions', items: [{ label: L(caps?.locale, '刷新', 'Refresh'), action: 'reload', style: 'primary' }] },
        ],
      }),
      data: async (scope, emit, caps) => {
        const r = await exec(['tail -n 30 /data/local/tmp/ascend.log 2>/dev/null || echo "(没有日志)"'], 12_000)
        const text = r.ok ? r.out.trim() : (r.err || '').trim()
        const rows = text.split('\n').filter(Boolean).slice(-28)
        emit({
          head: rows.length ? L(caps?.locale, `最近 ${rows.length} 行`, `Last ${rows.length} lines`) : L(caps?.locale, '日志为空', 'Empty'),
          lines: rows.map((t) => ({ title: t.slice(0, 120), trailing: '' })),
        })
        return () => {}
      },
      actions: {
        reload: async () => ({ refresh: true }),
      },
    })

    // ---- 加号面板的两个快捷入口 ----
    ctx.dshGo.on('doctor', async (scope, event) => {
      const g = await cachedGather(event?.locale, true)
      if (!g.alive) return { toast: L(event?.locale, '通道没起来：模块页点「操作」', 'Bridge down: tap Action in KernelSU') }
      return { toast: L(event?.locale, `体检：${g.score} 项通过`, `Checks: ${g.score}`), open: 'panel:root' }
    })

    ctx.dshGo.on('openlog', () => ({ open: 'panel:log' }))

    // ---- 输入框上方「复制诊断」 ----
    ctx.dshGo.on('copydiag', async (scope, event) => {
      const g = await cachedGather(event?.locale)
      if (!g.alive) return { toast: L(event?.locale, '通道没起来，没什么可复制的', 'Bridge is down') }
      const lines = [
        `score: ${g.score}`,
        ...Object.entries(g.info).map(([k, v]) => `${k}: ${v}`),
      ]
      return { copy: lines.join('\n').slice(0, 8000), toast: L(event?.locale, '已复制', 'Copied') }
    })
  })
}
