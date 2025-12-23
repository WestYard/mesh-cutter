# Unity PBR Shader 标准实现

## 📁 文件说明

### 1. `StandardPBR.shader` - 核心实现
完整的基于物理的渲染Shader，包含：
- ✅ Cook-Torrance BRDF模型
- ✅ GGX法线分布函数（D）
- ✅ Smith几何遮蔽函数（G）
- ✅ Schlick菲涅尔近似（F）
- ✅ ForwardBase和ForwardAdd多Pass支持
- ✅ 阴影接收与投射
- ✅ 法线贴图支持
- ✅ 金属度/光滑度工作流

### 2. `PBR_Theory.md` - 原理详解
深入讲解PBR的物理原理：
- 能量守恒原则
- 微表面理论
- 菲涅尔效应
- BRDF方程推导
- 各核心函数详解
- 数学公式说明

### 3. `README_Usage.md` - 使用指南
实用的使用教程：
- 快速开始步骤
- 参数配置说明
- 材质预设示例
- 纹理制作规范
- 性能优化建议
- 常见问题解答

---

## 🚀 快速使用

### 在Unity中应用

1. **创建材质**
   - 右键 → Create → Material
   - Shader选择：`Custom/StandardPBR`

2. **基础设置**
   ```
   Color: 基础颜色
   Metallic: 0-1 (非金属到金属)
   Smoothness: 0-1 (粗糙到光滑)
   ```

3. **常见材质参数**
   
   **木材**：Metallic=0.0, Smoothness=0.2
   
   **塑料**：Metallic=0.0, Smoothness=0.6
   
   **抛光金属**：Metallic=1.0, Smoothness=0.9

---

## 💡 核心原理总结

### PBR方程
```
Lo = (kd * albedo/π + ks * DFG/(4·(n·v)·(n·l))) · Li · (n·l)
```

### 三大基本原则

1. **能量守恒**
   - 反射光 ≤ 入射光
   - kd + ks = 1

2. **菲涅尔效应**
   - 掠射角反射更强
   - F = F0 + (1-F0)·(1-cosθ)⁵

3. **微表面理论**
   - 粗糙度控制微表面分布
   - 通过D、G函数模拟

---

## 📊 函数实现对照

| 函数 | 模型 | 用途 |
|-----|------|------|
| D | GGX/Trowbridge-Reitz | 法线分布（高光形状） |
| G | Smith's Schlick-GGX | 几何遮蔽（自阴影） |
| F | Schlick近似 | 菲涅尔反射 |

---

## 🎨 工作流说明

### 金属度/粗糙度工作流

**参数**：
- Albedo（反照率）
- Metallic（金属度）
- Roughness（粗糙度 = 1 - Smoothness）

**优势**：
- 参数直观易懂
- 物理含义明确
- Unity、Unreal标准工作流

**非金属（Metallic=0）**：
- 有漫反射
- 低反射率（~4%）
- 反射为白色

**金属（Metallic=1）**：
- 无漫反射
- 高反射率（>70%）
- 反射有颜色（基于Albedo）

---

## 🔧 技术规格

### Shader属性
```csharp
_Color          : 基础颜色
_MainTex        : 反照率贴图
_Metallic       : 金属度 (0-1)
_Smoothness     : 光滑度 (0-1)
_BumpMap        : 法线贴图
_BumpScale      : 法线强度
_OcclusionMap   : AO遮挡贴图
_OcclusionStrength : 遮挡强度
_EmissionColor  : 自发光颜色
_EmissionMap    : 自发光贴图
```

### Pass结构
```
Pass 1: ForwardBase
  - 主方向光
  - 环境光
  - 阴影接收

Pass 2: ForwardAdd
  - 点光源
  - 聚光灯
  - 光源衰减

Pass 3: ShadowCaster
  - 投射阴影
```

---

## 📐 数学公式速查

### Cook-Torrance镜面项
```
f_specular = (D·F·G) / (4·(n·v)·(n·l))
```

### GGX分布
```
D_GGX = α² / (π·((n·h)²·(α²-1)+1)²)
```

### Smith几何函数
```
G_Smith = G₁(v)·G₁(l)
G₁(v) = (n·v) / ((n·v)·(1-k)+k)
k = (roughness+1)²/8
```

### Schlick菲涅尔
```
F_Schlick = F₀ + (1-F₀)·(1-(h·v))⁵
```

---

## 🎯 应用场景

### 适合
✅ 学习PBR原理
✅ 实验和原型开发
✅ 自定义特效需求
✅ 理解Unity Standard Shader内部机制

### 生产建议
- 简单场景：可直接使用
- 复杂项目：建议用Unity Standard（更优化）
- 特殊需求：基于此Shader扩展

---

## 🔬 扩展可能

可以在此基础上添加：

1. **IBL（基于图像的光照）**
   - 环境反射（Reflection Probe）
   - 辐照度贴图（Irradiance Map）
   - BRDF查找表（LUT）

2. **高级材质**
   - 各向异性（Anisotropic）
   - 透明涂层（Clear Coat）
   - 次表面散射（SSS）
   - 布料/天鹅绒

3. **性能优化**
   - 预计算查找表
   - 移动端简化版本
   - LOD切换

---

## 📚 学习路径

### 初学者
1. 阅读`README_Usage.md`快速上手
2. 在Unity中创建材质测试
3. 调整参数观察效果

### 进阶
1. 阅读`PBR_Theory.md`理解原理
2. 分析`StandardPBR.shader`代码
3. 修改Shader尝试不同效果

### 高级
1. 实现IBL环境光照
2. 添加自定义材质模型
3. 优化性能和质量平衡

---

## 🌟 核心代码片段

### 完整PBR光照计算
```glsl
// 计算D、F、G
float D = DistributionGGX(N, H, roughness);
vec3 F = FresnelSchlick(max(dot(H, V), 0.0), F0);
float G = GeometrySmith(N, V, L, roughness);

// Cook-Torrance镜面反射
vec3 specular = (D * F * G) / (4.0 * max(dot(N,V), 0.0) * max(dot(N,L), 0.0));

// 能量守恒
vec3 kS = F;
vec3 kD = (1.0 - kS) * (1.0 - metallic);

// 漫反射
vec3 diffuse = kD * albedo / PI;

// 最终颜色
vec3 Lo = (diffuse + specular) * radiance * max(dot(N, L), 0.0);
```

---

## 📖 参考资料

- **[Real Shading in Unreal Engine 4](https://blog.selfshadow.com/publications/s2013-shading-course/karis/s2013_pbs_epic_notes_v2.pdf)** - Epic Games
- **[Physically Based Shading at Disney](https://media.disneyanimation.com/uploads/production/publication_asset/48/asset/s2012_pbs_disney_brdf_notes_v3.pdf)** - Disney
- **[LearnOpenGL - PBR](https://learnopengl.com/PBR/Theory)** - 优秀教程
- **[Unity Standard Shader](https://docs.unity3d.com/Manual/shader-StandardShader.html)** - 官方文档

---

## ⚖️ 许可证

本实现遵循项目根目录的LICENSE文件

---

## 💬 反馈与贡献

如有问题或建议，欢迎提交Issue或Pull Request

---

**Happy Rendering! 🎨✨**

记住：好的PBR不是关于复杂的数学，而是关于理解光如何在真实世界中工作。
