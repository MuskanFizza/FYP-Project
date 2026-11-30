import chromadb
from sentence_transformers import SentenceTransformer

from app.config import settings

VECTOR_DB_PATH = settings.chroma_dir
COLLECTION_NAME = "curiocortex_materials"
VECTOR_DB_PATH.mkdir(parents=True, exist_ok=True)

_client = chromadb.PersistentClient(path=str(VECTOR_DB_PATH))
collection = _client.get_or_create_collection(name=COLLECTION_NAME)
_embedding_model = None


def get_embedding_model():
    global _embedding_model
    if _embedding_model is None:
        _embedding_model = SentenceTransformer("all-MiniLM-L6-v2")
    return _embedding_model


def store_material_chunks(material: dict, chunks: list[dict]) -> list[str]:
    if not chunks:
        return []
    documents = [chunk["content"] for chunk in chunks]
    vectors = get_embedding_model().encode(documents, show_progress_bar=False).tolist()
    ids = [
        f"mat_{material['material_id']}_chunk_{index + 1}"
        for index in range(len(chunks))
    ]
    metadata = [
        {
            "material_id": int(material["material_id"]),
            "course_id": int(material.get("course_id") or -1),
            "allocation_id": int(material.get("allocation_id") or -1),
            "topic_id": int(chunk.get("topic_id") or -1),
            "page_number": int(chunk.get("page_number") or 0),
            "week_no": int(material.get("week_no") or 0),
            "visibility": material.get("visibility", "private"),
        }
        for chunk in chunks
    ]
    collection.upsert(ids=ids, documents=documents, embeddings=vectors, metadatas=metadata)
    return ids


def delete_material_chunks(material_id: int) -> None:
    existing = collection.get(where={"material_id": int(material_id)})
    if existing.get("ids"):
        collection.delete(ids=existing["ids"])
