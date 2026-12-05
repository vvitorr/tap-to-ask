from pydantic import BaseModel


class Detection(BaseModel):
    label: str
    confidence: float
    box: list[float]  # [x, y, w, h], normalized 0..1


class AskContext(BaseModel):
    detections: list[Detection] = []
    selected_index: int | None = None

    def as_text(self) -> str:
        lines = [
            f"{'*' if i == self.selected_index else '-'} {d.label} ({d.confidence:.0%}) caixa={[round(v, 2) for v in d.box]}"
            for i, d in enumerate(self.detections)
        ]
        return "Deteções (* = objeto selecionado):\n" + "\n".join(lines) if lines else "Sem deteções."
