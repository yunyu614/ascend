// Ascend · dsh-go 原生插件
//
// 这个插件本身不持有任何特权：它只是调用容器里的 ascend 客户端，
// 把 KernelSU 模块 ascend 的状态和设备信息画到手机界面上。
//
// 两条纪律：
//   1. 客户端路径每次现查，不在加载时定死（模块可能在插件之后才铺好客户端）
//   2. 点按一律先回 pending，慢活放到 result 里跑（App 只等 3 秒）
import { execFile } from 'node:child_process'
import { existsSync } from 'node:fs'
import { homedir } from 'node:os'

export const name = 'local-ascend'

const CANDIDATES = [
  '/usr/local/bin/ascend',
  `${homedir()}/.local/bin/ascend`,
  '/usr/bin/ascend',
]

let cliPath = null
let cliCheckedAt = 0

// 现查客户端：装模块之前是 null，装完之后下一次调用就能用上
function cli() {
  if (cliPath && existsSync(cliPath)) return cliPath
  if (cliPath === null && Date.now() - cliCheckedAt < 5_000) return null
  cliCheckedAt = Date.now()
  cliPath = CANDIDATES.find((p) => {
    try { return existsSync(p) } catch { return false }
  }) || null
  return cliPath
}

const CACHE_MS = 30_000
let cache = { at: 0, value: null }
let last = null

function exec(args, timeout = 30_000) {
  return new Promise((resolve) => {
    const bin = cli()
    if (!bin) return resolve({ ok: false, out: '', err: '没找到 ascend 客户端', missing: true })
    execFile(bin, args, { timeout, maxBuffer: 1 << 20 }, (err, stdout, stderr) => {
      resolve({ ok: !err, out: String(stdout || ''), err: String(stderr || ''), missing: false })
    })
  })
}

const zh = (locale) => !String(locale || '').startsWith('en')
const L = (locale, cn, en) => (zh(locale) ? cn : en)

// 一条命令把设备信息取回来，比来回连十次省事
// 容器里没有 /data，取不到时退回根分区，别让整行消失
const INFO_SCRIPT = [
  'echo "model=$(getprop ro.product.model)"',
  'echo "brand=$(getprop ro.product.brand)"',
  'echo "android=$(getprop ro.build.version.release)"',
  'echo "sdk=$(getprop ro.build.version.sdk)"',
  'echo "kernel=$(uname -r)"',
  'echo "selinux=$(getenforce)"',
  'echo "uptime=$(uptime | sed "s/.*up //;s/,.*//" | tr -s " ")"',
  'd=$(df -h /data 2>/dev/null | tail -1); [ -n "$d" ] && echo "disk=$(echo "$d" | tr -s " " | cut -d" " -f3,2,5)" || echo "disk=$(df -h / 2>/dev/null | tail -1 | tr -s " " | cut -d" " -f3,2,5)"',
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
  const status = await exec(['--status'], 8_000)
  const alive = status.ok && status.out.includes('桥正常')

  if (!alive) {
    const why = (status.err || '').trim().split('\n').filter(Boolean).pop() || ''
    return {
      alive: false,
      note: !cli()
        ? L(locale, '容器里没有 ascend，先装模块', 'ascend not found in this container')
        : (why || L(locale, '桥没在跑：KernelSU 模块页点「操作」，或重启手机', 'Bridge is down: tap Action in KernelSU or reboot')),
      rows: [],
      info: {},
      score: '—',
      ok: 0,
      warn: 0,
      total: 0,
    }
  }

  const [rawInfo, doc] = await Promise.all([
    exec([INFO_SCRIPT], 20_000),
    exec(['doctor', '--json'], 50_000),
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
    ok: parsed.ok || 0,
    warn: parsed.warn || 0,
    total: parsed.total || 0,
  }
}

async function cachedGather(locale, force = false) {
  const now = Date.now()
  if (!force && cache.value && now - cache.at < CACHE_MS) return cache.value
  const value = await gather(locale)
  cache = { at: now, value }
  last = value
  return value
}

function diagText(g) {
  const lines = [
    `status: ${g.alive ? 'up' : 'down'}`,
    `score: ${g.score}`,
    `cli: ${cli() || 'not found'}`,
    ...Object.entries(g.info || {}).map(([k, v]) => `${k}: ${v}`),
    ...(g.rows || []).map((r) => `- ${r.title}: ${r.trailing} ${r.subtitle}`),
  ]
  return lines.join('\n').slice(0, 8000)
}

function infoItems(info, locale) {
  const items = {}
  if (info.model) items[L(locale, '机型', 'Model')] = `${info.brand ? info.brand + ' ' : ''}${info.model}`
  if (info.android) items[L(locale, '系统', 'Android')] = `Android ${info.android}${info.sdk ? ` (SDK ${info.sdk})` : ''}`
  if (info.kernel) items[L(locale, '内核', 'Kernel')] = String(info.kernel).slice(0, 42)
  if (info.selinux) items['SELinux'] = info.selinux
  if (info.uptime) items[L(locale, '已运行', 'Uptime')] = info.uptime
  if (info.disk) items[L(locale, '磁盘 已用/总量', 'Disk used/total')] = info.disk
  return items
}

export function apply(ctx) {
  ctx.inject(['dshGo'], (ctx) => {
    // ---- 输入框上方状态条 ----
    ctx.dshGo.strip('link', (scope, emit, caps) => {
      const locale = caps?.locale
      let stop = false
      const tick = async () => {
        const r = await exec(['--status'], 8_000)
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
      // 面板数据是推送，不受点按 3 秒限制；慢活放这里跑来
      data: async (scope, emit, caps) => {
        const locale = caps?.locale
        const g = await cachedGather(locale)
        emit({
          state: g.alive ? L(locale, '正常', 'up') : L(locale, '断开', 'down'),
          stateTone: g.alive ? 'good' : 'bad',
          score: g.score,
          scoreCaption: g.total ? `${g.ok}${g.warn ? L(locale, ` · ${g.warn} 项受限`, ` · ${g.warn} limited`) : ''}` : '',
          infoRows: infoItems(g.info, locale),
          note: g.note,
          noteTone: g.alive ? (g.warn ? 'warn' : 'good') : 'bad',
          rows: g.rows.slice(0, 12),
        })
        return () => {}
      },
      actions: {
        // 清缓存并让 App 重取 data，体检在 data 里跑，点按立刻返回
        refresh: (scope, event) => {
          cache = { at: 0, value: null }
          return {
            toast: L(event?.locale, '正在重新体检', 'Rechecking'),
            refresh: true,
          }
        },
        copydiag: (scope, event) => {
          if (!last) {
            return { toast: L(event?.locale, '还在体检，稍后再点一次', 'Still checking, try again') }
          }
          return {
            copy: diagText(last),
            toast: L(event?.locale, '诊断已复制', 'Copied'),
          }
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

    // ---- 加号面板 ----
    ctx.dshGo.on('doctor', (scope, event) => ({
      pending: { label: L(event?.locale, '正在体检', 'Checking'), timeoutMs: 60_000 },
      result: async () => {
        const g = await cachedGather(event?.locale, true)
        if (!g.alive) {
          return { toast: L(event?.locale, '通道没起来：模块页点「操作」', 'Bridge down: tap Action in KernelSU') }
        }
        return { toast: L(event?.locale, `体检：${g.score} 项通过`, `Checks: ${g.score}`) }
      },
    }))

    ctx.dshGo.on('openlog', () => ({ open: 'panel:log' }))

    // ---- 输入框上方「复制诊断」 ----
    ctx.dshGo.on('copydiag', (scope, event) => ({
      pending: { label: L(event?.locale, '正在取诊断', 'Collecting'), timeoutMs: 60_000 },
      result: async () => {
        const g = await cachedGather(event?.locale)
        if (!g.alive) {
          return { toast: L(event?.locale, '通道没起来，没什么可复制的', 'Bridge is down') }
        }
        return { copy: diagText(g), toast: L(event?.locale, '已复制', 'Copied') }
      },
    }))
  })
}
