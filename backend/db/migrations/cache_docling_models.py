
from docling.datamodel.base_models import InputFormat
from docling.datamodel.pipeline_options import PdfPipelineOptions
from docling.document_converter import DocumentConverter, PdfFormatOption
from docling.pipeline.standard_pdf_pipeline import StandardPdfPipeline

print("Preparing Docling PDF models...")

pipeline_options = PdfPipelineOptions()

# Enable required processing features
pipeline_options.do_ocr = True
pipeline_options.do_table_structure = True

# Initialize converter and download/cache required models
converter = DocumentConverter(
    format_options={
        InputFormat.PDF: PdfFormatOption(
            pipeline_options=pipeline_options
        )
    }
)

print("Docling PDF models are initialized.")
print("Models should now be downloaded or loaded from cache.")