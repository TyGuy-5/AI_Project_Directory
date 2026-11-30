import sys
import os
import json
import zipfile
import re
import xml.etree.ElementTree as ET

def clean_html_to_paragraphs(html_str):
    # Remove script and style tags
    html_str = re.sub(r'<script[^>]*>.*?</script>', '', html_str, flags=re.DOTALL | re.IGNORECASE)
    html_str = re.sub(r'<style[^>]*>.*?</style>', '', html_str, flags=re.DOTALL | re.IGNORECASE)
    
    # Replace block tags with paragraph breaks
    html_str = re.sub(r'</?(?:p|div|h[1-6]|section|article|blockquote|li)[^>]*>', '\n\n', html_str, flags=re.IGNORECASE)
    html_str = re.sub(r'<br\s*/?>', '\n', html_str, flags=re.IGNORECASE)
    
    # Strip remaining HTML tags
    text = re.sub(r'<[^>]+>', ' ', html_str)
    
    # Decode basic HTML entities
    text = text.replace('&nbsp;', ' ').replace('&mdash;', '—').replace('&ndash;', '–')
    text = text.replace('&ldquo;', '“').replace('&rdquo;', '”').replace('&lsquo;', '‘').replace('&rsquo;', '’')
    text = text.replace('&quot;', '"').replace('&amp;', '&').replace('&lt;', '<').replace('&gt;', '>')
    
    # Split paragraphs and normalize whitespace
    raw_paras = text.split('\n\n')
    paras = []
    for p in raw_paras:
        clean_p = ' '.join(p.split())
        if len(clean_p) > 2: # Keep non-trivial paragraphs
            paras.append(clean_p)
            
    return '\n\n'.join(paras)

def parse_epub(epub_path):
    if not os.path.exists(epub_path):
        return {'error': f'File not found: {epub_path}'}
        
    # Guard against macOS AppleDouble hidden files (._filename.epub)
    base_name = os.path.basename(epub_path)
    if base_name.startswith('._'):
        clean_target = os.path.join(os.path.dirname(epub_path), base_name[2:])
        if os.path.exists(clean_target):
            epub_path = clean_target

        
    try:
        with zipfile.ZipFile(epub_path, 'r') as z:
            # 1. Parse container.xml to locate root OPF
            try:
                container_data = z.read('META-INF/container.xml')
                container_root = ET.fromstring(container_data)
                rootfile = container_root.find('.//{*}rootfile')
                opf_path = rootfile.attrib['full-path']
            except Exception:
                # Fallback to search for .opf
                opfs = [f for f in z.namelist() if f.endswith('.opf')]
                if not opfs:
                    return {'error': 'No OPF found in EPUB'}
                opf_path = opfs[0]

            opf_dir = os.path.dirname(opf_path)
            opf_data = z.read(opf_path)
            opf_root = ET.fromstring(opf_data)

            # Metadata
            title_elem = opf_root.find('.//{*}title')
            creator_elem = opf_root.find('.//{*}creator')
            book_title = title_elem.text if title_elem is not None else ''
            book_author = creator_elem.text if creator_elem is not None else ''

            # Manifest map: id -> href
            manifest = {}
            for item in opf_root.findall('.//{*}manifest/{*}item'):
                manifest[item.attrib['id']] = item.attrib['href']

            # Spine list in order
            spine = []
            for itemref in opf_root.findall('.//{*}spine/{*}itemref'):
                idref = itemref.attrib['idref']
                if idref in manifest:
                    spine.append(manifest[idref])

            chapters = []
            for idx, href in enumerate(spine):
                full_href = os.path.join(opf_dir, href) if opf_dir else href
                # Normalize path within zip
                full_href = full_href.replace('\\', '/')
                try:
                    raw_bytes = z.read(full_href)
                    content = raw_bytes.decode('utf-8', errors='ignore')

                    # Extract title / heading
                    m_title = re.search(r'<title>(.*?)</title>', content, re.IGNORECASE | re.DOTALL)
                    title_tag = m_title.group(1).strip() if m_title else ''
                    
                    m_h = re.search(r'<h[1-4][^>]*>(.*?)</h[1-4]>', content, re.IGNORECASE | re.DOTALL)
                    heading = re.sub(r'<[^>]+>', '', m_h.group(1)).strip() if m_h else ''

                    m_body = re.search(r'<body[^>]*>(.*?)</body>', content, re.IGNORECASE | re.DOTALL)
                    body_content = m_body.group(1) if m_body else content

                    parsed_text = clean_html_to_paragraphs(body_content)

                    # Only include chapters with substantive reading text (> 120 chars)
                    if len(parsed_text) > 120:
                        ch_title = heading or title_tag or f'Chapter {len(chapters) + 1}'
                        # Clean up title
                        ch_title = ' '.join(ch_title.split())
                        ch_title = ch_title.replace('"', '').replace("'", "’")
                        if ch_title.lower() == 'cover' or len(ch_title) > 80:
                            ch_title = f'Chapter {len(chapters) + 1}'

                        chapters.append({
                            'id': f'ch-{len(chapters) + 1}',
                            'title': ch_title,
                            'content': parsed_text
                        })
                except Exception:
                    continue

            return {
                'title': book_title,
                'author': book_author,
                'totalChapters': len(chapters),
                'chapters': chapters
            }
    except Exception as e:
        return {'error': str(e)}

if __name__ == '__main__':
    if len(sys.argv) < 2:
        print(json.dumps({'error': 'Usage: parse_epub.py <path-to-epub>'}))
        sys.exit(1)
        
    res = parse_epub(sys.argv[1])
    print(json.dumps(res))
