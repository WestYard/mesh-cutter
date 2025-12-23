Shader "Custom/StandardPBR"
{
    Properties
    {
        // 基础颜色
        _Color ("Color", Color) = (1,1,1,1)
        _MainTex ("Albedo (RGB)", 2D) = "white" {}
        
        // PBR参数
        _Metallic ("Metallic", Range(0,1)) = 0.0
        _Smoothness ("Smoothness", Range(0,1)) = 0.5
        
        // 法线贴图
        _BumpMap ("Normal Map", 2D) = "bump" {}
        _BumpScale ("Normal Scale", Float) = 1.0
        
        // 遮挡贴图
        _OcclusionMap ("Occlusion", 2D) = "white" {}
        _OcclusionStrength ("Occlusion Strength", Range(0,1)) = 1.0
        
        // 自发光
        _EmissionColor ("Emission Color", Color) = (0,0,0)
        _EmissionMap ("Emission", 2D) = "white" {}
    }
    
    SubShader
    {
        Tags { "RenderType"="Opaque" "Queue"="Geometry" }
        LOD 200
        
        Pass
        {
            Tags { "LightMode"="ForwardBase" }
            
            CGPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #pragma multi_compile_fwdbase
            
            #include "UnityCG.cginc"
            #include "Lighting.cginc"
            #include "AutoLight.cginc"
            
            // 属性变量
            sampler2D _MainTex;
            float4 _MainTex_ST;
            fixed4 _Color;
            
            half _Metallic;
            half _Smoothness;
            
            sampler2D _BumpMap;
            float4 _BumpMap_ST;
            half _BumpScale;
            
            sampler2D _OcclusionMap;
            half _OcclusionStrength;
            
            fixed3 _EmissionColor;
            sampler2D _EmissionMap;
            
            struct appdata
            {
                float4 vertex : POSITION;
                float3 normal : NORMAL;
                float4 tangent : TANGENT;
                float2 uv : TEXCOORD0;
            };
            
            struct v2f
            {
                float4 pos : SV_POSITION;
                float2 uv : TEXCOORD0;
                float3 worldPos : TEXCOORD1;
                float3 worldNormal : TEXCOORD2;
                float3 worldTangent : TEXCOORD3;
                float3 worldBinormal : TEXCOORD4;
                SHADOW_COORDS(5)
            };
            
            // ========== PBR 核心函数 ==========
            
            // 1. 法线分布函数 D (GGX/Trowbridge-Reitz)
            float DistributionGGX(float3 N, float3 H, float roughness)
            {
                float a = roughness * roughness;
                float a2 = a * a;
                float NdotH = max(dot(N, H), 0.0);
                float NdotH2 = NdotH * NdotH;
                
                float nom = a2;
                float denom = (NdotH2 * (a2 - 1.0) + 1.0);
                denom = 3.14159265359 * denom * denom;
                
                return nom / max(denom, 0.0000001);
            }
            
            // 2. 几何遮蔽函数 G (Smith's Schlick-GGX)
            float GeometrySchlickGGX(float NdotV, float roughness)
            {
                float r = (roughness + 1.0);
                float k = (r * r) / 8.0;
                
                float nom = NdotV;
                float denom = NdotV * (1.0 - k) + k;
                
                return nom / max(denom, 0.0000001);
            }
            
            float GeometrySmith(float3 N, float3 V, float3 L, float roughness)
            {
                float NdotV = max(dot(N, V), 0.0);
                float NdotL = max(dot(N, L), 0.0);
                float ggx2 = GeometrySchlickGGX(NdotV, roughness);
                float ggx1 = GeometrySchlickGGX(NdotL, roughness);
                
                return ggx1 * ggx2;
            }
            
            // 3. 菲涅尔方程 F (Schlick近似)
            float3 FresnelSchlick(float cosTheta, float3 F0)
            {
                return F0 + (1.0 - F0) * pow(1.0 - cosTheta, 5.0);
            }
            
            // ========== 顶点着色器 ==========
            v2f vert(appdata v)
            {
                v2f o;
                o.pos = UnityObjectToClipPos(v.vertex);
                o.uv = TRANSFORM_TEX(v.uv, _MainTex);
                
                o.worldPos = mul(unity_ObjectToWorld, v.vertex).xyz;
                o.worldNormal = UnityObjectToWorldNormal(v.normal);
                o.worldTangent = UnityObjectToWorldDir(v.tangent.xyz);
                o.worldBinormal = cross(o.worldNormal, o.worldTangent) * v.tangent.w;
                
                TRANSFER_SHADOW(o);
                
                return o;
            }
            
            // ========== 片元着色器 ==========
            fixed4 frag(v2f i) : SV_Target
            {
                // 1. 采样纹理
                fixed4 albedo = tex2D(_MainTex, i.uv) * _Color;
                
                // 2. 法线映射
                float3 tangentNormal = UnpackNormal(tex2D(_BumpMap, i.uv));
                tangentNormal.xy *= _BumpScale;
                float3x3 TBN = float3x3(
                    normalize(i.worldTangent),
                    normalize(i.worldBinormal),
                    normalize(i.worldNormal)
                );
                float3 N = normalize(mul(tangentNormal, TBN));
                
                // 3. 计算方向向量
                float3 V = normalize(_WorldSpaceCameraPos - i.worldPos);
                float3 L = normalize(_WorldSpaceLightPos0.xyz);
                float3 H = normalize(V + L);
                
                // 4. PBR 材质参数
                float roughness = 1.0 - _Smoothness;
                float metallic = _Metallic;
                
                // 5. 计算 F0 (金属度插值)
                float3 F0 = float3(0.04, 0.04, 0.04);
                F0 = lerp(F0, albedo.rgb, metallic);
                
                // 6. Cook-Torrance BRDF 计算
                float D = DistributionGGX(N, H, roughness);
                float G = GeometrySmith(N, V, L, roughness);
                float3 F = FresnelSchlick(max(dot(H, V), 0.0), F0);
                
                // 7. 镜面反射项
                float3 numerator = D * G * F;
                float denominator = 4.0 * max(dot(N, V), 0.0) * max(dot(N, L), 0.0);
                float3 specular = numerator / max(denominator, 0.001);
                
                // 8. 能量守恒：kS + kD = 1
                float3 kS = F;
                float3 kD = float3(1.0, 1.0, 1.0) - kS;
                kD *= 1.0 - metallic; // 金属没有漫反射
                
                // 9. 计算出射辐射率
                float NdotL = max(dot(N, L), 0.0);
                float3 radiance = _LightColor0.rgb;
                
                // Lambert漫反射
                float3 diffuse = kD * albedo.rgb / 3.14159265359;
                
                // 最终直接光照
                float3 Lo = (diffuse + specular) * radiance * NdotL;
                
                // 10. 环境光（简化）
                float3 ambient = float3(0.03, 0.03, 0.03) * albedo.rgb;
                
                // 11. 遮挡
                half occlusion = tex2D(_OcclusionMap, i.uv).r;
                occlusion = lerp(1.0, occlusion, _OcclusionStrength);
                ambient *= occlusion;
                
                // 12. 自发光
                float3 emission = tex2D(_EmissionMap, i.uv).rgb * _EmissionColor;
                
                // 13. 阴影
                float shadow = SHADOW_ATTENUATION(i);
                Lo *= shadow;
                
                // 14. 最终颜色
                float3 color = ambient + Lo + emission;
                
                // 15. HDR色调映射（简单Reinhard）
                color = color / (color + float3(1.0, 1.0, 1.0));
                
                // 16. Gamma校正
                color = pow(color, float3(1.0/2.2, 1.0/2.2, 1.0/2.2));
                
                return fixed4(color, 1.0);
            }
            
            ENDCG
        }
        
        // 附加光源Pass
        Pass
        {
            Tags { "LightMode"="ForwardAdd" }
            Blend One One
            ZWrite Off
            
            CGPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #pragma multi_compile_fwdadd_fullshadows
            
            #include "UnityCG.cginc"
            #include "Lighting.cginc"
            #include "AutoLight.cginc"
            
            sampler2D _MainTex;
            float4 _MainTex_ST;
            fixed4 _Color;
            half _Metallic;
            half _Smoothness;
            sampler2D _BumpMap;
            half _BumpScale;
            
            struct appdata
            {
                float4 vertex : POSITION;
                float3 normal : NORMAL;
                float4 tangent : TANGENT;
                float2 uv : TEXCOORD0;
            };
            
            struct v2f
            {
                float4 pos : SV_POSITION;
                float2 uv : TEXCOORD0;
                float3 worldPos : TEXCOORD1;
                float3 worldNormal : TEXCOORD2;
                float3 worldTangent : TEXCOORD3;
                float3 worldBinormal : TEXCOORD4;
                SHADOW_COORDS(5)
            };
            
            float DistributionGGX(float3 N, float3 H, float roughness)
            {
                float a = roughness * roughness;
                float a2 = a * a;
                float NdotH = max(dot(N, H), 0.0);
                float NdotH2 = NdotH * NdotH;
                float nom = a2;
                float denom = (NdotH2 * (a2 - 1.0) + 1.0);
                denom = 3.14159265359 * denom * denom;
                return nom / max(denom, 0.0000001);
            }
            
            float GeometrySchlickGGX(float NdotV, float roughness)
            {
                float r = (roughness + 1.0);
                float k = (r * r) / 8.0;
                float nom = NdotV;
                float denom = NdotV * (1.0 - k) + k;
                return nom / max(denom, 0.0000001);
            }
            
            float GeometrySmith(float3 N, float3 V, float3 L, float roughness)
            {
                float NdotV = max(dot(N, V), 0.0);
                float NdotL = max(dot(N, L), 0.0);
                float ggx2 = GeometrySchlickGGX(NdotV, roughness);
                float ggx1 = GeometrySchlickGGX(NdotL, roughness);
                return ggx1 * ggx2;
            }
            
            float3 FresnelSchlick(float cosTheta, float3 F0)
            {
                return F0 + (1.0 - F0) * pow(1.0 - cosTheta, 5.0);
            }
            
            v2f vert(appdata v)
            {
                v2f o;
                o.pos = UnityObjectToClipPos(v.vertex);
                o.uv = TRANSFORM_TEX(v.uv, _MainTex);
                o.worldPos = mul(unity_ObjectToWorld, v.vertex).xyz;
                o.worldNormal = UnityObjectToWorldNormal(v.normal);
                o.worldTangent = UnityObjectToWorldDir(v.tangent.xyz);
                o.worldBinormal = cross(o.worldNormal, o.worldTangent) * v.tangent.w;
                TRANSFER_SHADOW(o);
                return o;
            }
            
            fixed4 frag(v2f i) : SV_Target
            {
                fixed4 albedo = tex2D(_MainTex, i.uv) * _Color;
                
                float3 tangentNormal = UnpackNormal(tex2D(_BumpMap, i.uv));
                tangentNormal.xy *= _BumpScale;
                float3x3 TBN = float3x3(
                    normalize(i.worldTangent),
                    normalize(i.worldBinormal),
                    normalize(i.worldNormal)
                );
                float3 N = normalize(mul(tangentNormal, TBN));
                
                float3 V = normalize(_WorldSpaceCameraPos - i.worldPos);
                
                // 点光源/聚光灯方向计算
                #ifdef USING_DIRECTIONAL_LIGHT
                    float3 L = normalize(_WorldSpaceLightPos0.xyz);
                    float attenuation = 1.0;
                #else
                    float3 L = normalize(_WorldSpaceLightPos0.xyz - i.worldPos);
                    float distance = length(_WorldSpaceLightPos0.xyz - i.worldPos);
                    float attenuation = 1.0 / (1.0 + distance * distance);
                #endif
                
                float3 H = normalize(V + L);
                
                float roughness = 1.0 - _Smoothness;
                float metallic = _Metallic;
                
                float3 F0 = float3(0.04, 0.04, 0.04);
                F0 = lerp(F0, albedo.rgb, metallic);
                
                float D = DistributionGGX(N, H, roughness);
                float G = GeometrySmith(N, V, L, roughness);
                float3 F = FresnelSchlick(max(dot(H, V), 0.0), F0);
                
                float3 numerator = D * G * F;
                float denominator = 4.0 * max(dot(N, V), 0.0) * max(dot(N, L), 0.0);
                float3 specular = numerator / max(denominator, 0.001);
                
                float3 kS = F;
                float3 kD = float3(1.0, 1.0, 1.0) - kS;
                kD *= 1.0 - metallic;
                
                float NdotL = max(dot(N, L), 0.0);
                float3 radiance = _LightColor0.rgb * attenuation;
                
                float3 diffuse = kD * albedo.rgb / 3.14159265359;
                float3 Lo = (diffuse + specular) * radiance * NdotL;
                
                float shadow = SHADOW_ATTENUATION(i);
                Lo *= shadow;
                
                return fixed4(Lo, 1.0);
            }
            
            ENDCG
        }
        
        // 阴影投射Pass
        UsePass "Legacy Shaders/VertexLit/SHADOWCASTER"
    }
    
    FallBack "Standard"
}
