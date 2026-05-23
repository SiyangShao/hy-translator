import Foundation
import MLX
import MLXLMCommon
import MLXNN

// Port of mlx-lm's hunyuan dense path, scoped to Hy-MT2-1.8B.

private final class HunyuanDynamicNTKAlphaRoPE: Module, OffsetLayer, ArrayOffsetLayer {
    private let dimensions: Int
    private let _freqs: MLXArray

    init(dimensions: Int, base: Float, scalingAlpha: Float) {
        self.dimensions = dimensions
        let adjustedBase = base * pow(scalingAlpha, Float(dimensions) / Float(dimensions - 2))
        let indices = MLXArray(stride(from: 0, to: dimensions, by: 2)).asType(.float32)
        self._freqs = MLX.pow(adjustedBase, indices / Float(dimensions))
        super.init()
    }

    func callAsFunction(_ x: MLXArray, offset: Int = 0) -> MLXArray {
        MLXFast.RoPE(
            x,
            dimensions: dimensions,
            traditional: false,
            base: nil,
            scale: 1.0,
            offset: offset,
            freqs: _freqs
        )
    }

    func callAsFunction(_ x: MLXArray, offset: MLXArray) -> MLXArray {
        MLXFast.RoPE(
            x,
            dimensions: dimensions,
            traditional: false,
            base: nil,
            scale: 1.0,
            offset: offset,
            freqs: _freqs
        )
    }
}

private final class HunyuanDenseAttention: Module {
    let args: HunyuanDenseConfiguration
    let scale: Float

    @ModuleInfo(key: "q_proj") var wq: Linear
    @ModuleInfo(key: "k_proj") var wk: Linear
    @ModuleInfo(key: "v_proj") var wv: Linear
    @ModuleInfo(key: "o_proj") var wo: Linear

    @ModuleInfo(key: "query_layernorm") var queryLayerNorm: RMSNorm?
    @ModuleInfo(key: "key_layernorm") var keyLayerNorm: RMSNorm?

    let rope: HunyuanDynamicNTKAlphaRoPE

    init(_ args: HunyuanDenseConfiguration) {
        self.args = args

        let dim = args.hiddenSize
        let heads = args.attentionHeads
        let kvHeads = args.kvHeads
        let headDim = args.headDim

        self.scale = pow(Float(headDim), -0.5)

        _wq.wrappedValue = Linear(dim, heads * headDim, bias: args.attentionBias)
        _wk.wrappedValue = Linear(dim, kvHeads * headDim, bias: args.attentionBias)
        _wv.wrappedValue = Linear(dim, kvHeads * headDim, bias: args.attentionBias)
        _wo.wrappedValue = Linear(heads * headDim, dim, bias: args.attentionBias)

        if args.useQKNorm {
            _queryLayerNorm.wrappedValue = RMSNorm(dimensions: headDim, eps: args.rmsNormEps)
            _keyLayerNorm.wrappedValue = RMSNorm(dimensions: headDim, eps: args.rmsNormEps)
        }

        rope = HunyuanDynamicNTKAlphaRoPE(
            dimensions: headDim,
            base: args.ropeTheta,
            scalingAlpha: args.ropeScaling?["alpha"]?.asFloat() ?? 1.0
        )
    }

    func callAsFunction(
        _ x: MLXArray, mask: MLXFast.ScaledDotProductAttentionMaskMode, cache: KVCache?
    ) -> MLXArray {
        let (B, L) = (x.dim(0), x.dim(1))

        var queries = wq(x)
        var keys = wk(x)
        var values = wv(x)

        queries = queries.reshaped(B, L, args.attentionHeads, -1).transposed(0, 2, 1, 3)
        keys = keys.reshaped(B, L, args.kvHeads, -1).transposed(0, 2, 1, 3)
        values = values.reshaped(B, L, args.kvHeads, -1).transposed(0, 2, 1, 3)

        let offset = cache?.ropeOffset
        queries = applyRotaryPosition(rope, to: queries, offset: offset)
        keys = applyRotaryPosition(rope, to: keys, offset: offset)

        if let queryLayerNorm, let keyLayerNorm {
            queries = queryLayerNorm(queries)
            keys = keyLayerNorm(keys)
        }

        let output = attentionWithCacheUpdate(
            queries: queries,
            keys: keys,
            values: values,
            cache: cache,
            scale: scale,
            mask: mask
        )
        .transposed(0, 2, 1, 3)
        .reshaped(B, L, -1)

        return wo(output)
    }
}

private final class HunyuanDenseMLP: Module, UnaryLayer {
    @ModuleInfo(key: "gate_proj") var gate: Linear
    @ModuleInfo(key: "down_proj") var down: Linear
    @ModuleInfo(key: "up_proj") var up: Linear

    init(dimensions: Int, hiddenDimensions: Int) {
        _gate.wrappedValue = Linear(dimensions, hiddenDimensions, bias: false)
        _down.wrappedValue = Linear(hiddenDimensions, dimensions, bias: false)
        _up.wrappedValue = Linear(dimensions, hiddenDimensions, bias: false)
    }

    func callAsFunction(_ x: MLXArray) -> MLXArray {
        down(silu(gate(x)) * up(x))
    }
}

private final class HunyuanDenseTransformerBlock: Module {
    @ModuleInfo(key: "self_attn") var attention: HunyuanDenseAttention
    @ModuleInfo(key: "mlp") var mlp: HunyuanDenseMLP

    @ModuleInfo(key: "input_layernorm") var inputLayerNorm: RMSNorm
    @ModuleInfo(key: "post_attention_layernorm") var postAttentionLayerNorm: RMSNorm

    init(_ args: HunyuanDenseConfiguration) {
        _attention.wrappedValue = HunyuanDenseAttention(args)
        _mlp.wrappedValue = HunyuanDenseMLP(
            dimensions: args.hiddenSize,
            hiddenDimensions: args.intermediateSize
        )
        _inputLayerNorm.wrappedValue = RMSNorm(dimensions: args.hiddenSize, eps: args.rmsNormEps)
        _postAttentionLayerNorm.wrappedValue = RMSNorm(
            dimensions: args.hiddenSize,
            eps: args.rmsNormEps
        )
    }

    func callAsFunction(
        _ x: MLXArray, mask: MLXFast.ScaledDotProductAttentionMaskMode, cache: KVCache?
    ) -> MLXArray {
        var residual = attention(inputLayerNorm(x), mask: mask, cache: cache)
        let h = x + residual
        residual = mlp(postAttentionLayerNorm(h))
        return h + residual
    }
}

public final class HunyuanDenseModelInner: Module {
    @ModuleInfo(key: "embed_tokens") var embedTokens: Embedding

    fileprivate let layers: [HunyuanDenseTransformerBlock]
    let norm: RMSNorm

    init(_ args: HunyuanDenseConfiguration) {
        precondition(args.vocabularySize > 0)

        _embedTokens.wrappedValue = Embedding(
            embeddingCount: args.vocabularySize,
            dimensions: args.hiddenSize
        )
        layers = (0 ..< args.hiddenLayers).map { _ in HunyuanDenseTransformerBlock(args) }
        norm = RMSNorm(dimensions: args.hiddenSize, eps: args.rmsNormEps)
    }

    func callAsFunction(_ inputs: MLXArray, cache: [KVCache]? = nil) -> MLXArray {
        var h = embedTokens(inputs)
        let mask = createAttentionMask(h: h, cache: cache?.first)

        for (index, layer) in layers.enumerated() {
            h = layer(h, mask: mask, cache: cache?[index])
        }

        return norm(h)
    }
}

public final class HunyuanDenseModel: Module, LLMModel, KVCacheDimensionProvider {
    public let vocabularySize: Int
    public let kvHeads: [Int]

    public let model: HunyuanDenseModelInner
    let configuration: HunyuanDenseConfiguration

    @ModuleInfo(key: "lm_head") var lmHead: Linear?

    public init(_ args: HunyuanDenseConfiguration) {
        self.configuration = args
        self.vocabularySize = args.vocabularySize
        self.kvHeads = (0 ..< args.hiddenLayers).map { _ in args.kvHeads }
        self.model = HunyuanDenseModelInner(args)

        if !args.tieWordEmbeddings {
            _lmHead.wrappedValue = Linear(args.hiddenSize, args.vocabularySize, bias: false)
        }
    }

    public func callAsFunction(_ inputs: MLXArray, cache: [KVCache]?) -> MLXArray {
        let out = model(inputs, cache: cache)
        if let lmHead {
            return lmHead(out)
        }
        return model.embedTokens.asLinear(out)
    }

    public func sanitize(weights: [String: MLXArray]) -> [String: MLXArray] {
        var weights = weights

        if configuration.tieWordEmbeddings {
            weights["lm_head.weight"] = nil
        }

        if weights["model.layers.0.mlp.gate_and_up_proj.weight"] != nil {
            var newWeights: [String: MLXArray] = [:]
            for (key, value) in weights {
                if key.contains("gate_and_up_proj") {
                    let splits = value.split(parts: 2, axis: 0)
                    newWeights[key.replacingOccurrences(of: "gate_and_up_proj", with: "up_proj")] =
                        splits[0]
                    newWeights[key.replacingOccurrences(of: "gate_and_up_proj", with: "gate_proj")] =
                        splits[1]
                } else {
                    newWeights[key] = value
                }
            }
            weights = newWeights
        }

        return weights.filter {
            !$0.key.contains("self_attn.rotary_emb.inv_freq")
        }
    }
}

public struct HunyuanDenseConfiguration: Decodable, Sendable {
    var modelType: String
    var hiddenSize: Int
    var hiddenLayers: Int
    var intermediateSize: Int
    var attentionHeads: Int
    var rmsNormEps: Float
    var vocabularySize: Int
    var kvHeads: Int
    var headDim: Int
    var ropeTheta: Float
    var ropeScaling: [String: StringOrNumber]?
    var attentionBias: Bool
    var tieWordEmbeddings: Bool
    var useQKNorm: Bool
    var useCLA: Bool
    var claShareFactor: Int
    var numExperts: Int
    var moeTopK: Int
    var numSharedExpert: Int
    var useMixedMLPMoE: Bool

    enum CodingKeys: String, CodingKey {
        case modelType = "model_type"
        case hiddenSize = "hidden_size"
        case hiddenLayers = "num_hidden_layers"
        case intermediateSize = "intermediate_size"
        case attentionHeads = "num_attention_heads"
        case rmsNormEps = "rms_norm_eps"
        case vocabularySize = "vocab_size"
        case kvHeads = "num_key_value_heads"
        case headDim = "head_dim"
        case attentionHeadDim = "attention_head_dim"
        case ropeTheta = "rope_theta"
        case ropeScaling = "rope_scaling"
        case attentionBias = "attention_bias"
        case tieWordEmbeddings = "tie_word_embeddings"
        case useQKNorm = "use_qk_norm"
        case useCLA = "use_cla"
        case claShareFactor = "cla_share_factor"
        case numExperts = "num_experts"
        case moeTopK = "moe_topk"
        case numSharedExpert = "num_shared_expert"
        case useMixedMLPMoE = "use_mixed_mlp_moe"
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        modelType = try container.decode(String.self, forKey: .modelType)
        hiddenSize = try container.decode(Int.self, forKey: .hiddenSize)
        hiddenLayers = try container.decode(Int.self, forKey: .hiddenLayers)
        intermediateSize = try container.decode(Int.self, forKey: .intermediateSize)
        attentionHeads = try container.decode(Int.self, forKey: .attentionHeads)
        rmsNormEps = try container.decode(Float.self, forKey: .rmsNormEps)
        vocabularySize = try container.decode(Int.self, forKey: .vocabularySize)
        kvHeads = try container.decode(Int.self, forKey: .kvHeads)
        headDim =
            try container.decodeIfPresent(Int.self, forKey: .headDim)
            ?? container.decodeIfPresent(Int.self, forKey: .attentionHeadDim)
            ?? (hiddenSize / attentionHeads)
        ropeTheta = try container.decodeIfPresent(Float.self, forKey: .ropeTheta) ?? 10_000
        ropeScaling = try container.decodeIfPresent(
            [String: StringOrNumber].self,
            forKey: .ropeScaling
        )
        attentionBias = try container.decodeIfPresent(Bool.self, forKey: .attentionBias) ?? false
        tieWordEmbeddings =
            try container.decodeIfPresent(Bool.self, forKey: .tieWordEmbeddings) ?? true
        useQKNorm = try container.decodeIfPresent(Bool.self, forKey: .useQKNorm) ?? true
        useCLA = try container.decodeIfPresent(Bool.self, forKey: .useCLA) ?? false
        claShareFactor = try container.decodeIfPresent(Int.self, forKey: .claShareFactor) ?? 2
        numExperts = try container.decodeIfPresent(Int.self, forKey: .numExperts) ?? 1
        moeTopK = try container.decodeIfPresent(Int.self, forKey: .moeTopK) ?? 1
        numSharedExpert = try container.decodeIfPresent(Int.self, forKey: .numSharedExpert) ?? 0
        useMixedMLPMoE =
            try container.decodeIfPresent(Bool.self, forKey: .useMixedMLPMoE) ?? false

        guard numExperts == 1 else {
            throw DecodingError.dataCorruptedError(
                forKey: .numExperts,
                in: container,
                debugDescription: "HunyuanDenseModel only supports dense Hy-MT2 models"
            )
        }
        guard !useCLA else {
            throw DecodingError.dataCorruptedError(
                forKey: .useCLA,
                in: container,
                debugDescription: "HunyuanDenseModel does not support CLA sharing yet"
            )
        }
    }
}

extension HunyuanDenseModel: LoRAModel {
    public var loraLayers: [Module] {
        model.layers
    }
}
