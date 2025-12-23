# Unity PBR Shader 原理详解

## 一、PBR核心概念

### 1.1 什么是PBR？
**Physically Based Rendering（基于物理的渲染）**是一种模拟真实世界光照物理原理的渲染方法，其目标是在不同光照条件下都能产生真实可信的结果。

### 1.2 PBR的三大基本原则

#### 1. 能量守恒（Energy Conservation）
- **原理**：反射的光能量永远不能超过入射光能量
- **实现**：漫反射 + 镜面反射 ≤ 1.0
- **意义**：确保材质在任何光照下都不会过亮

#### 2. 菲涅尔效应（Fresnel Effect）
- **原理**：物体表面反射率随视角变化
- **现象**：掠射角度看物体时，反射更强（如湖面倒影）
- **公式**：Schlick近似
```
F_Schlick = F0 + (1 - F0) * (1 - cosθ)^5
```

#### 3. 微表面理论（Microfacet Theory）
- **原理**：宏观平滑的表面在微观上由无数微小镜面组成
- **参数**：粗糙度（Roughness）控制微表面法线分布
- **结果**：
  - 光滑表面：微表面法线一致 → 锐利高光
  - 粗糙表面：微表面法线分散 → 模糊高光

---

## 二、BRDF方程详解

### 2.1 渲染方程
```
Lo(p,ωo) = ∫Ω f(p,ωi,ωo) Li(p,ωi) (n·ωi) dωi
```
- **Lo**: 出射辐射率
- **Li**: 入射辐射率
- **f**: BRDF（双向反射分布函数）
- **n·ωi**: Lambert余弦定律

### 2.2 Cook-Torrance BRDF

完整的BRDF分为两部分：

```
f(l,v) = kd * f_diffuse + ks * f_specular
```

#### **漫反射部分（Diffuse）**
```
f_lambert = albedo / π
```
- 最简单的Lambert漫反射模型
- 除以π是为了能量守恒

#### **镜面反射部分（Specular）**
```
f_cook-torrance = (D * F * G) / (4 * (ωo·n) * (ωi·n))
```

其中包含三个关键函数：

---

## 三、核心函数实现

### 3.1 法线分布函数 D（Normal Distribution Function）

**使用GGX/Trowbridge-Reitz分布**

```glsl
float DistributionGGX(vec3 N, vec3 H, float roughness)
{
    float a = roughness * roughness;
    float a2 = a * a;
    float NdotH = max(dot(N, H), 0.0);
    float NdotH2 = NdotH * NdotH;
    
    float nom = a2;
    float denom = (NdotH2 * (a2 - 1.0) + 1.0);
    denom = PI * denom * denom;
    
    return nom / denom;
}
```

**作用**：
- 统计微表面法线方向分布
- 决定高光的形状和大小
- roughness越大，分布越广，高光越模糊

**为什么用GGX？**
- 有更真实的高光拖尾效果
- 符合实际测量数据
- 迪士尼、虚幻、Unity都采用此模型

---

### 3.2 几何遮蔽函数 G（Geometry Function）

**使用Smith's Schlick-GGX模型**

```glsl
float GeometrySchlickGGX(float NdotV, float roughness)
{
    float r = (roughness + 1.0);
    float k = (r * r) / 8.0;
    
    float nom = NdotV;
    float denom = NdotV * (1.0 - k) + k;
    
    return nom / denom;
}

float GeometrySmith(vec3 N, vec3 V, vec3 L, float roughness)
{
    float NdotV = max(dot(N, V), 0.0);
    float NdotL = max(dot(N, L), 0.0);
    float ggx2 = GeometrySchlickGGX(NdotV, roughness);
    float ggx1 = GeometrySchlickGGX(NdotL, roughness);
    
    return ggx1 * ggx2;
}
```

**作用**：
- 模拟微表面自遮挡（Self-shadowing）
- 考虑观察方向和光照方向的遮蔽
- 粗糙表面遮蔽更严重

**两种遮蔽**：
1. **Shadowing**：光线被微表面遮挡
2. **Masking**：反射光被微表面遮挡

---

### 3.3 菲涅尔方程 F（Fresnel Equation）

**使用Schlick近似**

```glsl
vec3 FresnelSchlick(float cosTheta, vec3 F0)
{
    return F0 + (1.0 - F0) * pow(1.0 - cosTheta, 5.0);
}
```

**参数说明**：
- **cosTheta**：视角与半程向量的夹角余弦（dot(H, V)）
- **F0**：垂直入射时的基础反射率
  - 非金属（电介质）：~0.04（4%反射率）
  - 金属：使用反照率（albedo）作为F0

**F0值表**：
| 材质 | F0值 |
|-----|------|
| 水 | 0.02 |
| 塑料 | 0.03-0.05 |
| 玻璃 | 0.04-0.05 |
| 钻石 | 0.17 |
| 铁 | (0.56, 0.57, 0.58) |
| 铜 | (0.95, 0.64, 0.54) |
| 金 | (1.00, 0.71, 0.29) |

---

## 四、金属度与粗糙度工作流

### 4.1 金属度（Metallic）

**作用**：
```glsl
vec3 F0 = vec3(0.04); // 非金属
F0 = mix(F0, albedo, metallic); // 插值

// 能量守恒
vec3 kD = (1.0 - kS) * (1.0 - metallic);
```

**物理意义**：
- **metallic = 0**：电介质（非金属）
  - 有漫反射
  - 低反射率（~4%）
  - 反射为白色（无色反射）
  
- **metallic = 1**：导体（金属）
  - 无漫反射（能量全反射）
  - 高反射率（>70%）
  - 反射有颜色（基于albedo）

### 4.2 粗糙度（Roughness）

```glsl
float roughness = 1.0 - smoothness;
```

**影响范围**：
- **粗糙度 → D函数**：高光大小
- **粗糙度 → G函数**：边缘暗化程度
- **粗糙度 → 环境反射**：模糊程度（mipmap级别）

**视觉效果**：
- **roughness = 0**：完美镜面（锐利高光）
- **roughness = 1**：完全漫反射（无高光）

---

## 五、完整光照流程

### 5.1 直接光照计算步骤

```glsl
// 1. 计算方向向量
vec3 N = normalize(normal);
vec3 V = normalize(viewDir);
vec3 L = normalize(lightDir);
vec3 H = normalize(V + L);

// 2. 计算D、F、G
float D = DistributionGGX(N, H, roughness);
vec3 F = FresnelSchlick(max(dot(H, V), 0.0), F0);
float G = GeometrySmith(N, V, L, roughness);

// 3. Cook-Torrance镜面反射
vec3 numerator = D * G * F;
float denominator = 4.0 * max(dot(N, V), 0.0) * max(dot(N, L), 0.0);
vec3 specular = numerator / max(denominator, 0.001);

// 4. 能量守恒
vec3 kS = F; // 镜面反射比例
vec3 kD = vec3(1.0) - kS; // 漫反射比例
kD *= (1.0 - metallic); // 金属无漫反射

// 5. 漫反射
vec3 diffuse = kD * albedo / PI;

// 6. 最终出射光
float NdotL = max(dot(N, L), 0.0);
vec3 Lo = (diffuse + specular) * radiance * NdotL;
```

### 5.2 间接光照（Image-Based Lighting）

对于完整的PBR，还需要：

1. **漫反射环境光**
   - 使用Irradiance Map（辐照度贴图）
   - 预计算球谐函数（Spherical Harmonics）

2. **镜面反射环境光**
   - 使用预过滤的Environment Map
   - Split-Sum近似
   - BRDF积分查找表（LUT）

---

## 六、优化与注意事项

### 6.1 数值稳定性
```glsl
// 避免除零
float denom = max(denominator, 0.001);

// 避免负值
float NdotL = max(dot(N, L), 0.0);
```

### 6.2 Gamma校正
```glsl
// Linear转sRGB
color = pow(color, vec3(1.0/2.2));
```

### 6.3 HDR与色调映射
```glsl
// Reinhard色调映射
vec3 mapped = hdrColor / (hdrColor + vec3(1.0));

// ACES色调映射（更电影化）
vec3 ACESFilm(vec3 x) {
    float a = 2.51;
    float b = 0.03;
    float c = 2.43;
    float d = 0.59;
    float e = 0.14;
    return saturate((x*(a*x+b))/(x*(c*x+d)+e));
}
```

---

## 七、参数设置指南

### 7.1 常见材质参数

| 材质类型 | Albedo | Metallic | Roughness |
|---------|--------|----------|-----------|
| 木材 | (0.6, 0.4, 0.2) | 0.0 | 0.8 |
| 塑料 | 任意颜色 | 0.0 | 0.3-0.6 |
| 混凝土 | (0.5, 0.5, 0.5) | 0.0 | 0.9 |
| 生锈金属 | (0.6, 0.3, 0.2) | 0.7 | 0.6 |
| 抛光金属 | (1.0, 0.7, 0.3) | 1.0 | 0.1 |
| 磨砂金属 | 灰色 | 1.0 | 0.4 |

### 7.2 Albedo值范围（线性空间）

- **非金属**：30-240 sRGB（0.05-0.9 linear）
- **金属**：180-255 sRGB（0.5-1.0 linear）
- **避免**：纯黑（0）或纯白（1）

---

## 八、与Unity Standard Shader对比

Unity内置的Standard Shader就是PBR实现：

| 特性 | Unity Standard | 自定义PBR |
|-----|---------------|-----------|
| BRDF模型 | Cook-Torrance | 相同 ✓ |
| D函数 | GGX | 相同 ✓ |
| G函数 | Smith | 相同 ✓ |
| F函数 | Schlick | 相同 ✓ |
| IBL | 完整支持 | 需额外实现 |
| 性能优化 | 高度优化 | 基础实现 |

---

## 九、进阶主题

### 9.1 各向异性高光（Anisotropic）
- 用于头发、拉丝金属
- 需要切线空间计算

### 9.2 透明涂层（Clear Coat）
- 车漆效果
- 双层菲涅尔

### 9.3 次表面散射（Subsurface Scattering）
- 皮肤、蜡烛
- 需要厚度贴图

### 9.4 布料模型（Fabric/Cloth）
- 天鹅绒、丝绸
- Charlie sheen项

---

## 十、参考资料

1. **[Real Shading in Unreal Engine 4](https://blog.selfshadow.com/publications/s2013-shading-course/karis/s2013_pbs_epic_notes_v2.pdf)**
   - Epic Games的权威PBR文档

2. **[Physically Based Shading at Disney](https://media.disneyanimation.com/uploads/production/publication_asset/48/asset/s2012_pbs_disney_brdf_notes_v3.pdf)**
   - 迪士尼原则化BRDF

3. **[LearnOpenGL PBR](https://learnopengl.com/PBR/Theory)**
   - 优秀的PBR教程

4. **Unity文档**
   - [Standard Shader](https://docs.unity3d.com/Manual/shader-StandardShader.html)
   - [Lighting Mode](https://docs.unity3d.com/Manual/LightMode.html)

---

## 总结

PBR的核心是**物理真实性**和**艺术可控性**的平衡：

✅ **优势**：
- 在各种光照下表现一致
- 参数直观易懂（金属度、粗糙度）
- 更真实的视觉效果

⚠️ **挑战**：
- 计算复杂度较高
- 需要高质量的纹理资产
- 理解物理原理有学习曲线

通过理解上述原理和实现，你可以创建出高质量的PBR材质和Shader！
