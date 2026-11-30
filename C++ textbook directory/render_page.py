import sys
import Quartz

pdf_url = Quartz.CFURLCreateFromFileSystemRepresentation(None, b"Cpp_Textbook_Final.pdf", len("Cpp_Textbook_Final.pdf"), False)
pdf_doc = Quartz.CGPDFDocumentCreateWithURL(pdf_url)

if pdf_doc:
    page = Quartz.CGPDFDocumentGetPage(pdf_doc, 7)
    if page:
        rect = Quartz.CGPDFPageGetBoxRect(page, Quartz.kCGPDFMediaBox)
        context = Quartz.CGBitmapContextCreate(None, int(rect.size.width), int(rect.size.height), 8, 0, Quartz.CGColorSpaceCreateDeviceRGB(), Quartz.kCGImageAlphaPremultipliedLast)
        Quartz.CGContextSetRGBFillColor(context, 1, 1, 1, 1)
        Quartz.CGContextFillRect(context, rect)
        Quartz.CGContextDrawPDFPage(context, page)
        image = Quartz.CGBitmapContextCreateImage(context)
        dest_url = Quartz.CFURLCreateFromFileSystemRepresentation(None, b"page7.png", len("page7.png"), False)
        dest = Quartz.CGImageDestinationCreateWithURL(dest_url, "public.png", 1, None)
        Quartz.CGImageDestinationAddImage(dest, image, None)
        Quartz.CGImageDestinationFinalize(dest)
        print("Done")
