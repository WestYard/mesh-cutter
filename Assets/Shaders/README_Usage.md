# PBR Shader 使用指南

## 快速开始

### 1. 创建材质

1. 在Unity中，右键点击 `Project` 窗口
2. 选择 `Create > Material`
3. 在Inspector中，将Shader设置为 `Custom/StandardPBR`

### 2. 配置参数

#### 基础设置
```
Color: 基础颜色（建议在30-240 sRGB范围内）
Albedo (RGB): 反照率贴图
```

#### PBR参数
```
Metallic: 金属度
  - 0.0 = 非金属（木材、塑料、石头）
  - 1.0 = 金属（铁、铜、金）
  
Smoothness: 光滑度
  - 0.0 = 粗糙（混凝土、粗布）
  - 1.0 = 光滑（镜面、抛光金属）
```

#### 法线贴图
```
Normal Map: 法线贴图（切线空间）
Normal Scale: 法线强度（0-1，默认1.0）
```

#### 遮挡贴图
```
Occlusion: AO贴图（控制环境光遮蔽）
Occlusion Strength: 遮蔽强度（0-1）
```

#### 自发光
```
Emission Color: 自发光颜色
Emission Map: 自发光贴图
```

---

## 材质预设示例

### 木材
```
Albedo: (153, 102, 51) / RGB(0.6, 0.4, 0.2)
Metallic: 0.0
Smoothness: 0.2
```

### 塑料（红色）
```
Albedo: (204, 51, 51) / RGB(0.8, 0.2, 0.2)
Metallic: 0.0
Smoothness: 0.6
```

### 抛光金属
```
Albedo: (192, 192, 192) / RGB(0.75, 0.75, 0.75)
Metallic: 1.0
Smoothness: 0.9
```

### 生锈铁
```
Albedo: (153, 76, 51) / RGB(0.6, 0.3, 0.2)
Metallic: 0.7
Smoothness: 0.4
```

### 黄金
```
Albedo: (255, 181, 74) / RGB(1.0, 0.71, 0.29)
Metallic: 1.0
Smoothness: 0.85
```

### 石头
```
Albedo: (128, 128, 128) / RGB(0.5, 0.5, 0.5)
Metallic: 0.0
Smoothness: 0.15
```

---

## Shader特性说明

### 支持的光照模式

✅ **ForwardBase Pass**
- 主方向光
- 环境光
- 光照贴图
- 阴影接收

✅ **ForwardAdd Pass**
- 点光源
- 聚光灯
- 额外的方向光
- 光源衰减

✅ **ShadowCaster Pass**
- 投射阴影

### 性能特点

- **Shader Model**: 3.0+
- **指令数**: ~200条（高质量）
- **适用平台**: PC, Console, Mobile (high-end)
- **优化建议**: 
  - 移动平台可考虑简化G函数
  - 使用LOD降低远距离复杂度

---

## 纹理制作建议

### Albedo贴图
- ✅ 使用纯色信息，不包含光影
- ✅ 避免纯黑或纯白
- ✅ sRGB色彩空间
- ❌ 不要烘焙AO到Albedo

### Normal贴图
- ✅ 切线空间法线贴图
- ✅ 使用蓝色作为"无变化"基准
- ✅ Normal Map类型导入
- ❌ 不要使用对象空间法线

### Metallic贴图
- ✅ 灰度图（0=非金属，1=金属）
- ✅ 通常是二值化的（0或1）
- ✅ Linear色彩空间
- ⚠️  很少使用中间值

### Roughness贴图
- ✅ 灰度图（0=光滑，1=粗糙）
- ✅ 可以有渐变和细节
- ✅ Linear色彩空间
- 💡 可与Metallic打包在一起

### AO贴图
- ✅ 灰度图（1=无遮挡，0=完全遮挡）
- ✅ 捕捉小缝隙的阴影
- ✅ Linear色彩空间
- 💡 可与Roughness/Metallic打包

---

## 纹理打包方案

为了优化性能，常见的纹理打包方式：

### 方案1：Standard Unity方式
```
_MainTex.rgb     → Albedo
_MetallicGlossMap.r → Metallic
_MetallicGlossMap.a → Smoothness
_OcclusionMap.r  → AO
```

### 方案2：Unreal Engine方式
```
ORM贴图：
- R通道 → AO
- G通道 → Roughness
- B通道 → Metallic
```

---

## 常见问题

### Q: 为什么材质看起来太暗？
A: 检查以下几点：
1. Albedo值是否太低（<30 sRGB）
2. 场景是否有足够的光源
3. 是否启用了Gamma校正
4. AO强度是否过高

### Q: 金属材质没有颜色？
A: 
- 确保Metallic = 1.0
- 检查Albedo是否有颜色（金属的颜色来自Albedo）
- 非金属的反射是白色的，金属才有彩色反射

### Q: 高光太强或太弱？
A: 调整Smoothness参数：
- 太强：降低Smoothness
- 太弱：提高Smoothness或增加光源强度

### Q: 如何添加环境反射（IBL）？
A: 当前版本使用简化的环境光。完整IBL需要：
1. 预过滤的环境贴图（Reflection Probe）
2. Irradiance Map（辐照度图）
3. BRDF LUT（查找表）

可以使用Unity的Reflection Probe作为替代方案。

---

## 性能优化建议

### 1. 纹理优化
```
Albedo: 512-2048 (DXT1/BC1)
Normal: 512-2048 (DXT5/BC5)
Metallic/Smoothness: 512-1024 (DXT1/BC1)
```

### 2. LOD设置
```
LOD 200: 完整PBR（近距离）
LOD 100: 简化Specular（中距离）
LOD 0:   Lambert漫反射（远距离）
```

### 3. 移动平台优化
- 降低纹理分辨率
- 使用简化的几何函数
- 减少光源数量
- 考虑使用Mobile/Bumped Specular

---

## 与Unity Standard Shader对比

| 功能 | StandardPBR | Unity Standard |
|-----|-------------|----------------|
| Cook-Torrance BRDF | ✅ | ✅ |
| 自定义光照计算 | ✅ 完全控制 | ❌ 黑盒 |
| 性能 | 🔶 中等 | ✅ 高度优化 |
| IBL支持 | ❌ 简化版 | ✅ 完整 |
| 学习价值 | ✅ 理解原理 | ❌ 只会使用 |
| 可扩展性 | ✅ 易于修改 | ❌ 封闭 |

**建议**：
- 生产环境：使用Unity Standard Shader
- 学习和实验：使用本StandardPBR
- 特殊效果：基于本Shader扩展

---

## 扩展方向

基于当前实现，可以添加：

### 1. 各向异性（Anisotropic）
```glsl
// 添加切线方向参数
float at = roughness * (1.0 + anisotropy);
float ab = roughness * (1.0 - anisotropy);
```

### 2. 透明涂层（Clear Coat）
```glsl
// 第二层菲涅尔
float clearCoat = 0.5;
vec3 Fc = FresnelSchlick(NdotV, vec3(0.04)) * clearCoat;
```

### 3. 次表面散射（SSS）
```glsl
// 简化的SSS近似
float scatter = pow(saturate(dot(V, -L)), 12.0) * thickness;
diffuse += scatter * subsurfaceColor;
```

### 4. 细节法线（Detail Normal）
```glsl
// 混合两层法线
vec3 detailNormal = UnpackNormal(tex2D(_DetailNormal, uv * tiling));
vec3 finalNormal = BlendNormals(normalMap, detailNormal);
```

---

## 调试技巧

### 可视化调试模式

在Shader中添加以下代码进行调试：

```glsl
// 调试模式
#define DEBUG_MODE 0
// 0 = 正常渲染
// 1 = 仅Albedo
// 2 = 仅Metallic
// 3 = 仅Roughness
// 4 = 仅Normal
// 5 = 仅Specular
// 6 = 仅Diffuse

#if DEBUG_MODE == 1
    return fixed4(albedo.rgb, 1.0);
#elif DEBUG_MODE == 2
    return fixed4(metallic.xxx, 1.0);
#elif DEBUG_MODE == 3
    return fixed4(roughness.xxx, 1.0);
#elif DEBUG_MODE == 4
    return fixed4(N * 0.5 + 0.5, 1.0);
#elif DEBUG_MODE == 5
    return fixed4(specular, 1.0);
#elif DEBUG_MODE == 6
    return fixed4(diffuse, 1.0);
#endif
```

---

## 总结

这个PBR Shader实现了：

✅ 完整的Cook-Torrance BRDF
✅ GGX法线分布
✅ Smith几何函数
✅ Schlick菲涅尔近似
✅ 能量守恒
✅ 多光源支持
✅ 阴影接收与投射
✅ 法线贴图
✅ AO支持
✅ 自发光

通过理解和使用这个Shader，你可以：
- 🎓 深入理解PBR原理
- 🛠️ 创建自定义PBR效果
- 🎨 实现特殊材质需求
- 📈 优化渲染性能

开始创建你的材质吧！ 🚀
