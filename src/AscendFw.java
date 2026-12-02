import java.lang.reflect.*;
import java.util.*;

/**
 * AscendFw — framework bridge: talks to system services over binder.
 * Runs under app_process as root, talks to system services over binder with
 * normal (non-ShellCommand) transactions, which some vendor ROMs block in `cmd`.
 */
public class AscendFw {

  static final int FLAG_NEW_TASK = 0x10000000;

  // ---------- reflection helpers ----------

  static Method match(Class<?> c, String name, Object[] args) {
    for (Method m : c.getMethods()) {
      if (!m.getName().equals(name)) continue;
      Class<?>[] p = m.getParameterTypes();
      if (p.length != args.length) continue;
      boolean ok = true;
      for (int i = 0; i < p.length; i++) {
        if (args[i] == null) { if (p[i].isPrimitive()) { ok = false; break; } continue; }
        Class<?> w = wrap(p[i]);
        if (!w.isAssignableFrom(args[i].getClass()) && !p[i].isAssignableFrom(args[i].getClass())) { ok = false; break; }
      }
      if (ok) { m.setAccessible(true); return m; }
    }
    return null;
  }

  static Class<?> wrap(Class<?> c) {
    if (!c.isPrimitive()) return c;
    if (c == int.class) return Integer.class;
    if (c == long.class) return Long.class;
    if (c == boolean.class) return Boolean.class;
    if (c == float.class) return Float.class;
    if (c == double.class) return Double.class;
    if (c == short.class) return Short.class;
    if (c == byte.class) return Byte.class;
    if (c == char.class) return Character.class;
    return c;
  }

  static Object call(Object target, String name, Object... args) throws Exception {
    Method m = match(target.getClass(), name, args);
    if (m == null) throw new NoSuchMethodException(target.getClass().getName() + "." + name + "/" + args.length);
    return m.invoke(target, args);
  }

  /** 尝试所有同名同参数个数的重载，返回第一个不报错的 */
  static Object callAny(Object target, String name, Object... args) throws Exception {
    Throwable last = null;
    for (Method m : target.getClass().getMethods()) {
      if (!m.getName().equals(name) || m.getParameterCount() != args.length) continue;
      try {
        m.setAccessible(true);
        return m.invoke(target, args);
      } catch (InvocationTargetException e) {
        last = e.getCause() == null ? e : e.getCause();
      } catch (Throwable t) { last = t; }
    }
    if (last != null) throw new RuntimeException(String.valueOf(last.getMessage()), last);
    throw new NoSuchMethodException(target.getClass().getName() + "." + name + "/" + args.length);
  }

  static Object callStatic(Class<?> c, String name, Object... args) throws Exception {
    Method m = match(c, name, args);
    if (m == null) throw new NoSuchMethodException(c.getName() + "." + name + "/" + args.length);
    return m.invoke(null, args);
  }

  static Object field(Object target, String name) throws Exception {
    Class<?> c = target.getClass();
    while (c != null) {
      try { Field f = c.getDeclaredField(name); f.setAccessible(true); return f.get(target); }
      catch (NoSuchFieldException e) { c = c.getSuperclass(); }
    }
    throw new NoSuchFieldException(name);
  }

  static Object newInstance(String cls) throws Exception { return Class.forName(cls).getConstructor().newInstance(); }

  // ---------- service access ----------

  static Object binder(String name) throws Exception {
    Class<?> sm = Class.forName("android.os.ServiceManager");
    Method g = sm.getDeclaredMethod("getService", String.class);
    g.setAccessible(true);
    Object b = g.invoke(null, name);
    if (b == null) throw new IllegalStateException("服务不存在: " + name);
    return b;
  }

  static Object iface(String service, String stubClass) throws Exception {
    Object b = binder(service);
    Class<?> stub = Class.forName(stubClass + "$Stub");
    Method m = stub.getDeclaredMethod("asInterface", Class.forName("android.os.IBinder"));
    m.setAccessible(true);
    return m.invoke(null, b);
  }

  static Object iPackageManager() throws Exception { return iface("package", "android.content.pm.IPackageManager"); }
  static Object iActivityManager() throws Exception { return iface("activity", "android.app.IActivityManager"); }

  // system context (gives normal Java APIs, same binder channels)
  static Object systemContext() throws Exception {
    Class<?> at = Class.forName("android.app.ActivityThread");
    Object thread = at.getMethod("systemMain").invoke(null);
    return call(thread, "getSystemContext");
  }

  static Object intent(String target, String action, Map<String, String> extras) throws Exception {
    Object it = newInstance("android.content.Intent");
    if (action != null) call(it, "setAction", action);
    if (target != null) {
      if (target.contains("/")) {
        String[] p = target.split("/", 2);
        String cls = p[1].startsWith(".") ? p[0] + p[1] : p[1];
        call(it, "setClassName", p[0], cls);
      } else {
        call(it, "setPackage", target);
      }
    }
    if (extras != null) for (Map.Entry<String, String> e : extras.entrySet()) call(it, "putExtra", e.getKey(), e.getValue());
    call(it, "addFlags", FLAG_NEW_TASK);
    return it;
  }

  // ---------- commands ----------

  static int userOf(String[] args) {
    for (int i = 0; i < args.length; i++) if (args[i].equals("--user") && i + 1 < args.length) return Integer.parseInt(args[i + 1]);
    return 0;
  }

  static void pkgInfo(String pkg) throws Exception {
    Object pm = iPackageManager();
    Object pi = call(pm, "getPackageInfo", pkg, 0L, userOf(new String[0]));
    Object ai = field(pi, "applicationInfo");
    System.out.println("package=" + field(pi, "packageName"));
    System.out.println("uid=" + field(ai, "uid"));
    System.out.println("versionName=" + field(pi, "versionName"));
    String vc;
    try { vc = String.valueOf(call(pi, "getLongVersionCode")); }
    catch (Throwable t) { vc = String.valueOf(field(pi, "versionCode")); }
    System.out.println("versionCode=" + vc);
    System.out.println("sourceDir=" + field(ai, "sourceDir"));
    System.out.println("dataDir=" + field(ai, "dataDir"));
    System.out.println("targetSdk=" + field(ai, "targetSdkVersion"));
    System.out.println("system=" + (((Integer) field(ai, "flags") & 1) != 0));
  }

  static void pkgList(boolean thirdOnly) throws Exception {
    Object pm = iPackageManager();
    List<String> names = new ArrayList<String>();
    java.io.BufferedReader r = new java.io.BufferedReader(new java.io.FileReader("/data/system/packages.list"));
    String line;
    while ((line = r.readLine()) != null) {
      String[] p = line.trim().split("\\s+");
      if (p.length >= 2) names.add(p[0]);
    }
    r.close();
    Collections.sort(names);
    for (String n : names) {
      boolean system;
      try {
        Object ai = call(pm, "getApplicationInfo", n, 0L, 0);
        system = (((Integer) field(ai, "flags")) & 1) != 0;
      } catch (Throwable t) { continue; }
      if (thirdOnly && system) continue;
      System.out.println(n);
    }
  }

  static void pkgUninstall(String pkg, int flags) throws Exception {
    Object pm = iPackageManager();
    Object r = null;
    for (String m : new String[]{"deletePackageAsUser", "deletePackage"}) {
      try {
        if (m.equals("deletePackageAsUser")) r = call(pm, m, pkg, null, flags, 0);
        else r = call(pm, m, pkg, null, flags);
        System.out.println("ok " + m + " -> " + r);
        return;
      } catch (NoSuchMethodException e) { /* try next */ }
    }
    throw new IllegalStateException("没有可用的 deletePackage 签名");
  }

  static void pkgClear(String pkg) throws Exception {
    Object am = iActivityManager();
    for (String m : new String[]{"clearApplicationUserData"}) {
      try { Object r = call(am, m, pkg, null, 0); System.out.println("ok -> " + r); return; }
      catch (NoSuchMethodException e) { }
      try { Object r = call(am, m, pkg, null); System.out.println("ok -> " + r); return; }
      catch (NoSuchMethodException e) { }
    }
    throw new IllegalStateException("clearApplicationUserData 不可用");
  }

  static void pkgPerm(String pkg, String perm, boolean grant) throws Exception {
    Object pm = iPackageManager();
    if (grant) call(pm, "grantRuntimePermission", pkg, perm, 0);
    else call(pm, "revokeRuntimePermission", pkg, perm, 0);
    System.out.println("ok");
  }

  static void appStart(String target, int user) throws Exception {
    Object atms;
    try { atms = iface("activity_task", "android.app.IActivityTaskManager"); }
    catch (Throwable t) { atms = iActivityManager(); }
    Object it = intent(target, null, null);
    try {
      callAny(atms, "startActivityAsUser", null, null, null, it, null, null, null, 0, FLAG_NEW_TASK, null, null, user);
    } catch (Throwable t) {
      callAny(atms, "startActivityAsUser", (Object) null, (Object) null, (Object) null, it,
          (Object) null, (Object) null, (Object) null, 0, FLAG_NEW_TASK, (Object) null, (Object) null);
    }
    String pkg = target.contains("/") ? target.split("/")[0] : target;
    for (int i = 0; i < 12; i++) {
      Thread.sleep(400);
      java.util.List<?> tasks;
      try { tasks = (java.util.List<?>) callAny(atms, "getTasks", Integer.MAX_VALUE, false, false, 0); }
      catch (Throwable t) { break; }
      for (Object task : tasks) {
        Object cn = null;
        try { cn = field(task, "topActivity"); } catch (Throwable t) { continue; }
        if (cn == null) continue;
        String pn = (String) call(cn, "getPackageName");
        if (!pkg.equals(pn)) continue;
        int taskId = ((Number) field(task, "taskId")).intValue();
        try { callAny(atms, "moveTaskToFront", taskId, 0, null); }
        catch (Throwable t) {
          callAny(atms, "startActivityFromRecents", taskId, null);
        }
        System.out.println("ok start " + pkg + " task=" + taskId);
        return;
      }
    }
    System.out.println("ok start " + pkg + "（任务已建立，未能确认前台）");
  }

  static void appStop(String pkg, int user) throws Exception {
    Object am = iActivityManager();
    call(am, "forceStopPackage", pkg, user);
    System.out.println("ok stop " + pkg);
  }

  static void broadcast(String action, String target) throws Exception {
    Object ctx = systemContext();
    Object it = intent(target, action, null);
    call(it, "removeFlags", FLAG_NEW_TASK);
    call(ctx, "sendBroadcast", it);
    System.out.println("ok broadcast " + action);
  }

  static void userCurrent() throws Exception {
    Object am = iActivityManager();
    Object u = call(am, "getCurrentUser");
    System.out.println(field(u, "id") + " " + field(u, "name"));
  }

  static void probe() {
    String[][] checks = {
        {"binder", ""},
    };
    try { binder("package"); System.out.println("OK  binder"); } catch (Throwable t) { System.out.println("FAIL binder " + t); }
    try { iPackageManager(); System.out.println("OK  IPackageManager"); } catch (Throwable t) { System.out.println("FAIL IPackageManager " + t); }
    try { iActivityManager(); System.out.println("OK  IActivityManager"); } catch (Throwable t) { System.out.println("FAIL IActivityManager " + t); }
    try { Object ctx = systemContext(); System.out.println("OK  systemContext " + ctx.getClass().getName()); } catch (Throwable t) { System.out.println("FAIL systemContext " + t); }
    try { Object pm = iPackageManager(); call(pm, "getPackageInfo", "android", 0L, 0); System.out.println("OK  getPackageInfo"); } catch (Throwable t) { System.out.println("FAIL getPackageInfo " + t); }
    try { Object am = iActivityManager(); call(am, "getCurrentUser"); System.out.println("OK  getCurrentUser"); } catch (Throwable t) { System.out.println("FAIL getCurrentUser " + t); }
    try { Object ctx = systemContext(); call(ctx, "getContentResolver"); System.out.println("OK  contentResolver"); } catch (Throwable t) { System.out.println("FAIL contentResolver " + t); }
  }

  /** 退出前关掉 Looper，避免 app_process 在收尾阶段清理渲染线程时踩到已销毁的 mutex */
  static void quitLooper() {
    try {
      Class<?> looper = Class.forName("android.os.Looper");
      Object me = callStatic(looper, "myLooper");
      if (me != null) call(me, "quitSafely");
    } catch (Throwable ignored) { }
  }

  static void prepareLooper() {
    try {
      Class<?> looper = Class.forName("android.os.Looper");
      Object me = callStatic(looper, "myLooper");
      if (me == null) callStatic(looper, "prepare");
    } catch (Throwable ignored) { }
  }

  public static void main(String[] args) {
    int rc = 0;
    try {
      if (args.length == 0) { usage(); return; }
      String c = args[0];
      // probe 只走 binder，不需要 Looper。给主线程 prepare 会把 HwUI 相关线程带起来，
      // 进程退出时触发 HandleUsingDestroyedMutex（libhwui CommonWorkerThread）崩溃。
      if (!"probe".equals(c)) prepareLooper();
      if (c.equals("probe")) probe();
      else if (c.equals("pkg-info")) pkgInfo(args[1]);
      else if (c.equals("pkg-list")) pkgList(Arrays.asList(args).contains("--third"));
      else if (c.equals("pkg-uninstall")) pkgUninstall(args[1], Arrays.asList(args).contains("--keep") ? 1 : 0);
      else if (c.equals("pkg-clear")) pkgClear(args[1]);
      else if (c.equals("pkg-grant")) pkgPerm(args[1], args[2], true);
      else if (c.equals("pkg-revoke")) pkgPerm(args[1], args[2], false);
      else if (c.equals("app-start")) appStart(args[1], userOf(args));
      else if (c.equals("app-stop")) appStop(args[1], userOf(args));
      else if (c.equals("app-broadcast")) broadcast(args[1], args.length > 2 ? args[2] : null);
      else if (c.equals("user-current")) userCurrent();
      else if (c.equals("set-get") || c.equals("set-put"))
        System.out.println("设置读写请用：ascend set get|put <ns> <键> [值]（走 content 命令，比框架桥可靠）");
      else { System.out.println("未知命令: " + c); usage(); }
    } catch (InvocationTargetException e) {
      Throwable t = e.getCause() == null ? e : e.getCause();
      System.out.println("ERR " + t.getClass().getSimpleName() + ": " + t.getMessage());
      rc = 1;
    } catch (Throwable t) {
      System.out.println("ERR " + t.getClass().getSimpleName() + ": " + t.getMessage());
      rc = 1;
    } finally {
      quitLooper();
      System.exit(rc);
    }
  }

  static void usage() {
    System.out.println("用法: ascendfw <命令> [参数]");
    System.out.println("  probe | pkg-info <包> | pkg-list [--third] | pkg-uninstall <包> [--keep]");
    System.out.println("  pkg-clear <包> | pkg-grant <包> <权限> | pkg-revoke <包> <权限>");
    System.out.println("  app-start <包|包/类> | app-stop <包> | app-broadcast <action> [包/类]");
    System.out.println("  user-current");
  }
}
