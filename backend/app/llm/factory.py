from collections.abc import Mapping

from .base import LLMProvider

DEFAULT_MODELS = {
    "gemini": "gemini-3.5-flash-lite",
    "groq": "meta-llama/llama-4-scout-17b-16e-instruct",
}


def make_provider(env: Mapping[str, str]) -> LLMProvider:
    name = env.get("LLM_PROVIDER", "gemini").strip().lower()
    if name not in DEFAULT_MODELS:
        raise ValueError(f"Unknown LLM_PROVIDER {name!r}; expected gemini or groq")
    key = env.get(f"{name.upper()}_API_KEY", "")
    if not key:
        raise ValueError(f"{name.upper()}_API_KEY is not set")
    model = env.get("LLM_MODEL") or DEFAULT_MODELS[name]
    if name == "gemini":
        from .gemini import GeminiProvider
        return GeminiProvider(key, model)
    from .groq import GroqProvider
    return GroqProvider(key, model)
