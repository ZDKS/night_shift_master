extends Node
## 认知幻觉文本过滤中间件（v2.0）：
## 当 weight_cognitive 触发时，电子屏幕（HIS 病历、通讯消息）先渲染误导性错觉文本，
## 玩家二次核验或对照下视角纸质条例（绝对真实锚点）后还原真实信息。

func filter_digital_text(real_text: String, illusion_variant: String) -> Dictionary:
	if illusion_variant == "" or GameState.weight_cognitive <= 0.15:
		return {
			"is_hallucinated": false,
			"fake_text": real_text,
			"real_text": real_text
		}

	if randf() < GameState.weight_cognitive:
		return {
			"is_hallucinated": true,
			"fake_text": illusion_variant,
			"real_text": real_text
		}

	return {
		"is_hallucinated": false,
		"fake_text": real_text,
		"real_text": real_text
	}
