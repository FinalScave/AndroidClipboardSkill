package com.agenttools.androidclipboard;

import android.content.ClipData;
import android.os.IBinder;
import android.util.Base64;

import java.lang.reflect.Method;

public final class SetAndroidClipboard {
  private SetAndroidClipboard() {
  }

  public static void main(String[] args) throws Exception {
    if (args.length == 0) {
      throw new IllegalArgumentException("missing base64 text");
    }

    String text = decode(args[0]);
    String label = args.length > 1 ? decode(args[1]) : "AndroidClipboardSkill";
    ClipData clip = ClipData.newPlainText(label, text);

    Class<?> serviceManagerClass = Class.forName("android.os.ServiceManager");
    IBinder binder = (IBinder) serviceManagerClass
      .getMethod("getService", String.class)
      .invoke(null, "clipboard");
    if (binder == null) {
      throw new IllegalStateException("clipboard service is unavailable");
    }

    Class<?> clipboardStubClass = Class.forName("android.content.IClipboard$Stub");
    Object clipboard = clipboardStubClass
      .getMethod("asInterface", IBinder.class)
      .invoke(null, binder);
    Class<?> clipboardInterface = Class.forName("android.content.IClipboard");

    Method setPrimaryClip = findSetPrimaryClip(clipboardInterface);
    setPrimaryClip.invoke(clipboard, buildSetPrimaryClipArgs(setPrimaryClip, clip));
    System.out.print(text);
  }

  private static String decode(String base64) throws Exception {
    return new String(Base64.decode(base64, Base64.DEFAULT), "UTF-8");
  }

  private static Method findSetPrimaryClip(Class<?> clipboardInterface) {
    for (Method method : clipboardInterface.getMethods()) {
      if (!"setPrimaryClip".equals(method.getName())) {
        continue;
      }
      for (Class<?> parameterType : method.getParameterTypes()) {
        if (parameterType == ClipData.class) {
          return method;
        }
      }
    }
    throw new IllegalStateException("setPrimaryClip method was not found");
  }

  private static Object[] buildSetPrimaryClipArgs(Method method, ClipData clip) {
    Class<?>[] parameterTypes = method.getParameterTypes();
    Object[] args = new Object[parameterTypes.length];
    int stringIndex = 0;

    for (int i = 0; i < parameterTypes.length; i++) {
      Class<?> parameterType = parameterTypes[i];
      if (parameterType == ClipData.class) {
        args[i] = clip;
      } else if (parameterType == String.class) {
        args[i] = stringIndex++ == 0 ? "com.android.shell" : null;
      } else if (parameterType == int.class || parameterType == Integer.TYPE) {
        args[i] = 0;
      } else if (parameterType == boolean.class || parameterType == Boolean.TYPE) {
        args[i] = false;
      } else {
        args[i] = null;
      }
    }

    return args;
  }
}
