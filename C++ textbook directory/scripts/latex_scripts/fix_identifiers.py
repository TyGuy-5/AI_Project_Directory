
import re

def fix_identifier_escapes(input_file, output_file):
    with open(input_file, 'r', encoding='utf-8') as f:
        content = f.read()

    # Replace \textit{ with _ 
    content = content.replace(r'\\textit{', '_')

    # Replace } with _
    # This is tricky. A blanket replace is too dangerous.
    # Let's try to be specific.
    # memory}order -> memory_order
    # ..._ptr} -> ..._ptr
    # ..._t} -> ..._t
    # ..._v} -> ..._v
    # SEH}next -> SEH_next
    # alloc}bulk -> alloc_bulk
    # cxa_begin}cleanup -> cxa_begin_cleanup
    # remove_pointer}t -> remove_pointer_t
    # enable_if}t -> enable_if_t
    # append}t -> append_t
    # static_assert}t -> static_assert_t
    # for_each}t -> for_each_t
    # destructive}interference_size -> destructive_interference_size
    # _mm512}loadu_ps -> _mm512_loadu_ps
    # float}t -> float_t
    # DONT}ALIGN -> DONT_ALIGN
    # MALLOC}AND_CTOR -> MALLOC_AND_CTOR
    # GET_ROUNDING}MODE -> GET_ROUNDING_MODE
    # msg}type_t -> msg_type_t
    # msg}request -> msg_request
    # co}await -> co_await
    # maybe}unused -> maybe_unused
    
    # A more general approach with regex might be better,
    # but I will stick to simple replacements for now to avoid errors.
    
    replacements = {
        r'}': '_',
        r'\{': '{',
        r'\}': '}',
    }

    # This is still too broad. Let's do targeted replacements.
    
    content = re.sub(r'(\w+)\}(\w+)', r'\1_\2', content)


    with open(output_file, 'w', encoding='utf-8') as f:
        f.write(content)

if __name__ == '__main__':
    fix_identifier_escapes('full_latex_document.tex', 'full_latex_document.tex')
