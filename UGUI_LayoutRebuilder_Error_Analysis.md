# Unity UGUI LayoutRebuilder 报错分析

## 问题描述

**场景**：在打开界面时，对InputField组件的RectTransform调用 `LayoutRebuilder.ForceRebuildLayoutImmediate(_inputRect)` 时报错。

**报错信息**：
```
InvalidOperationException: Collection was modified; enumeration operation may not execute.
System.Collections.Generic.HashSet`1+Enumerator[T].MoveNext ()
UnityEngine.UI.FontUpdateTracker.RebuildForFont (UnityEngine.Font f)
UnityEngine.Font.InvokeTextureRebuilt_Internal (UnityEngine.Font font)
UnityEngine.UI.LayoutRebuilder:ForceRebuildLayoutImmediate(RectTransform)
```

---

## 问题根本原因

这是Unity UGUI的一个**已知并发问题**，具体原因如下：

### 1. 触发链路分析

```
ForceRebuildLayoutImmediate(InputField的RectTransform)
    ↓
触发Layout重建
    ↓
InputField中的Text组件更新
    ↓
Font.InvokeTextureRebuilt_Internal (字体纹理重建)
    ↓
FontUpdateTracker.RebuildForFont 被调用
    ↓
遍历 HashSet<Text> m_Tracked (正在遍历)
    ↓
某个Text组件的重建触发了新的FontUpdateTracker注册/注销
    ↓
修改了正在遍历的 HashSet → 异常抛出
```

### 2. FontUpdateTracker.cs 源码问题

在Unity UGUI源码 `Packages/com.unity.ugui@1.0.0/Runtime/UI/Core/FontUpdateTracker.cs` 中：

```csharp
// 第48行附近
public static void RebuildForFont(Font f)
{
    // 遍历HashSet
    foreach (var text in m_Tracked)  // 这里开始遍历
    {
        if (text.font == f)
        {
            text.FontTextureChanged();  // 这里可能触发集合修改
        }
    }
}
```

当 `text.FontTextureChanged()` 被调用时，可能会触发：
- 其他Text组件的注册（`TrackText`）
- 或者注销（`UntrackText`）
- 导致 `m_Tracked` HashSet在遍历中被修改

### 3. 为什么InputField特别容易触发

InputField组件包含：
- **Text 组件**（显示输入内容）
- **Placeholder 组件**（占位符文本）
- 两者可能使用相同或不同的Font
- 在Layout重建时，可能同时触发多个Text组件的字体更新
- 导致FontUpdateTracker的HashSet并发修改

---

## 解决方案

### 方案1：延迟调用（推荐）⭐

使用协程或下一帧调用，避免在同一帧内的复杂调用链：

```csharp
using UnityEngine;
using UnityEngine.UI;
using System.Collections;

public class InputFieldLayoutFix : MonoBehaviour
{
    [SerializeField] private RectTransform _inputRect;

    // 方式A：使用协程
    public void RebuildLayout()
    {
        StartCoroutine(RebuildLayoutNextFrame());
    }

    private IEnumerator RebuildLayoutNextFrame()
    {
        yield return null; // 等待一帧
        LayoutRebuilder.ForceRebuildLayoutImmediate(_inputRect);
    }

    // 方式B：使用Canvas.ForceUpdateCanvases()
    public void RebuildLayoutSafe()
    {
        Canvas.ForceUpdateCanvases(); // 先刷新所有Canvas
        LayoutRebuilder.ForceRebuildLayoutImmediate(_inputRect);
    }
}
```

### 方案2：分步重建

避免直接调用 `ForceRebuildLayoutImmediate`，改用标记重建：

```csharp
using UnityEngine;
using UnityEngine.UI;

public class SafeLayoutRebuild : MonoBehaviour
{
    [SerializeField] private RectTransform _inputRect;

    public void RebuildLayout()
    {
        // 标记为需要重建，让Unity在下一个Layout Pass处理
        LayoutRebuilder.MarkLayoutForRebuild(_inputRect);
    }
}
```

**优点**：
- 不会立即触发重建
- 让Unity在合适的时机统一处理
- 避免并发问题

**缺点**：
- 不是立即生效
- 如果需要立即获取布局结果会有问题

### 方案3：禁用并重新启用（适用于初始化场景）

如果是在打开界面时初始化：

```csharp
using UnityEngine;
using UnityEngine.UI;

public class InputFieldInitializer : MonoBehaviour
{
    [SerializeField] private InputField _inputField;
    [SerializeField] private RectTransform _inputRect;

    void Start()
    {
        InitializeInputField();
    }

    private void InitializeInputField()
    {
        // 1. 先禁用组件
        _inputField.enabled = false;
        
        // 2. 设置初始值和配置
        _inputField.text = "";
        // 其他配置...
        
        // 3. 重新启用
        _inputField.enabled = true;
        
        // 4. 延迟重建（如果需要）
        StartCoroutine(DelayedRebuild());
    }

    private System.Collections.IEnumerator DelayedRebuild()
    {
        yield return new WaitForEndOfFrame();
        LayoutRebuilder.ForceRebuildLayoutImmediate(_inputRect);
    }
}
```

### 方案4：Try-Catch包装（临时方案，不推荐）

```csharp
public void RebuildLayoutWithCatch()
{
    try
    {
        LayoutRebuilder.ForceRebuildLayoutImmediate(_inputRect);
    }
    catch (System.InvalidOperationException e)
    {
        Debug.LogWarning($"LayoutRebuilder异常，延迟重建: {e.Message}");
        StartCoroutine(RetryRebuild());
    }
}

private IEnumerator RetryRebuild()
{
    yield return null;
    LayoutRebuilder.ForceRebuildLayoutImmediate(_inputRect);
}
```

**注意**：这只是临时方案，不解决根本问题。

---

## 最佳实践建议

### 1. 界面打开时的初始化顺序

```csharp
public class UIPanel : MonoBehaviour
{
    [SerializeField] private RectTransform[] layoutElements;

    void OnEnable()
    {
        StartCoroutine(InitializeUI());
    }

    private IEnumerator InitializeUI()
    {
        // 步骤1：设置数据
        SetupData();
        
        // 步骤2：等待一帧，让Unity完成基础布局
        yield return null;
        
        // 步骤3：强制刷新Canvas
        Canvas.ForceUpdateCanvases();
        
        // 步骤4：再等待一帧
        yield return null;
        
        // 步骤5：现在可以安全地强制重建布局
        foreach (var element in layoutElements)
        {
            LayoutRebuilder.ForceRebuildLayoutImmediate(element);
        }
        
        // 步骤6：完成初始化
        OnInitializationComplete();
    }

    private void SetupData() { /* 设置UI数据 */ }
    private void OnInitializationComplete() { /* 完成回调 */ }
}
```

### 2. 运行时动态调整的处理

```csharp
public class DynamicLayoutManager : MonoBehaviour
{
    private bool isRebuilding = false;

    public void RequestRebuild(RectTransform target)
    {
        if (!isRebuilding)
        {
            StartCoroutine(RebuildCoroutine(target));
        }
    }

    private IEnumerator RebuildCoroutine(RectTransform target)
    {
        isRebuilding = true;
        
        // 使用标记方式
        LayoutRebuilder.MarkLayoutForRebuild(target);
        
        // 等待Unity处理
        yield return new WaitForEndOfFrame();
        
        // 如果还需要强制重建
        Canvas.ForceUpdateCanvases();
        
        isRebuilding = false;
    }
}
```

### 3. 检查是否真的需要 ForceRebuildLayoutImmediate

很多情况下，你可能不需要立即重建：

```csharp
// 不好的做法 ❌
void UpdateInputField(string text)
{
    _inputField.text = text;
    LayoutRebuilder.ForceRebuildLayoutImmediate(_inputRect); // 可能不需要
}

// 好的做法 ✅
void UpdateInputField(string text)
{
    _inputField.text = text;
    // Unity会自动在下一个Layout Pass重建
    // 或者使用标记方式
    LayoutRebuilder.MarkLayoutForRebuild(_inputRect);
}
```

---

## Unity版本相关信息

- **影响版本**：Unity 2018.x - 2021.x (UGUI 1.0.0)
- **Unity Bug Tracker**：这个问题在Unity Issue Tracker中有多个相关报告
- **官方状态**：已知问题，但由于涉及核心架构，修复可能破坏现有项目

### 升级建议

考虑使用Unity的新UI系统：
- **UI Toolkit (formerly UIElements)**：Unity 2021.2+ 推荐使用
- UI Toolkit不存在此问题，且性能更好

---

## 调试建议

如果问题持续出现，可以添加调试代码：

```csharp
using UnityEngine;
using UnityEngine.UI;

public class LayoutDebugger : MonoBehaviour
{
    public void SafeRebuild(RectTransform target)
    {
        Debug.Log($"[LayoutDebugger] 准备重建: {target.name}");
        Debug.Log($"[LayoutDebugger] 当前Canvas状态: {Canvas.willRenderCanvases}");
        
        // 检查组件状态
        var inputField = target.GetComponent<InputField>();
        if (inputField != null)
        {
            Debug.Log($"[LayoutDebugger] InputField.enabled: {inputField.enabled}");
            Debug.Log($"[LayoutDebugger] InputField.text: {inputField.text}");
        }

        try
        {
            Canvas.ForceUpdateCanvases();
            LayoutRebuilder.ForceRebuildLayoutImmediate(target);
            Debug.Log($"[LayoutDebugger] 重建成功");
        }
        catch (System.Exception e)
        {
            Debug.LogError($"[LayoutDebugger] 重建失败: {e.Message}\n{e.StackTrace}");
            // 使用备用方案
            StartCoroutine(RetryRebuildNextFrame(target));
        }
    }

    private System.Collections.IEnumerator RetryRebuildNextFrame(RectTransform target)
    {
        yield return null;
        Debug.Log($"[LayoutDebugger] 重试重建: {target.name}");
        LayoutRebuilder.ForceRebuildLayoutImmediate(target);
    }
}
```

---

## 总结

### 推荐方案排序

1. **方案1**：延迟到下一帧执行（最安全，推荐度⭐⭐⭐⭐⭐）
2. **方案2**：使用 `MarkLayoutForRebuild` 代替（简单有效，推荐度⭐⭐⭐⭐）
3. **方案3**：先 `Canvas.ForceUpdateCanvases()` 再重建（推荐度⭐⭐⭐）
4. **方案4**：Try-Catch包装（临时方案，推荐度⭐⭐）

### 核心原则

- **避免在同一帧内多次强制重建**
- **让Unity的Layout系统自然处理**，只在必要时强制重建
- **在UI初始化时给予足够的时间**让组件完成内部初始化
- **考虑升级到UI Toolkit**以获得更好的性能和稳定性

---

## 参考资料

- Unity官方文档：[UI Layout](https://docs.unity3d.com/Manual/UIAutoLayout.html)
- UGUI源码：`Packages/com.unity.ugui@1.0.0/Runtime/UI/Core/FontUpdateTracker.cs`
- Unity Forum相关讨论：搜索 "InvalidOperationException LayoutRebuilder"

