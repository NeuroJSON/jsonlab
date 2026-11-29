function test_jsonlab_zip(testname, fhandle, input, expected, varargin)
%
% test_jsonlab_zip(testname, fhandle, input, expected, ...)
%
% Like test_jsonlab, for output holding a compressed _ArrayZipData_ payload. Encoders may
% compress the same data to different (equally valid) bytes - zmat's zlib, or the jdai MEX
% backend's own deflate - so the text outside the payload must match exactly, and the payload
% must decompress to the same bytes as the expected one.
%
% -- this function is part of JSONLab toolbox (http://neurojson.org/jsonlab)
%

res = strtrim(fhandle('', input, varargin{:}));
method = regexp(expected, '_ArrayZipType_\W*(?:SU<\d+>)?(zlib|gzip|lzma|lzip|lz4hc|lz4|zstd)', 'tokens', 'once');
[rhead, rdata] = splitzip(res);
[ehead, edata] = splitzip(expected);

same = ~isempty(method) && strcmp(rhead, ehead) && ~isempty(rdata) && ~isempty(edata);
if (same)
    try
        unzipfun = str2func([method{1} 'decode']);
        a = unzipfun(rdata);
        b = unzipfun(edata);
        same = isequal(uint8(a(:)), uint8(b(:)));
    catch
        same = false;
    end
end

if (~same)
    warning('Test %s: failed: expected ''%s'', obtained ''%s''', testname, expected, res);
    return
end

fprintf(1, 'Testing %s: ok\n\toutput:''%s''\n', testname, res);
handleinfo = functions(fhandle);
loadfunname = regexprep(handleinfo.function, '^save', 'load');
loadfun = str2func(loadfunname);
try
    if (strcmp(loadfunname, 'loadbj'))
        newres = loadfun(fhandle('', input, varargin{:}, 'debug', 0), varargin{:});
    else
        newres = loadfun(res, varargin{:});
    end
    if (isequal(newres, input))
        fprintf(1, '\t%s successfully restored the input\n', loadfunname);
    end
catch
end

%% -------------------------------------------------------------------------
function [head, data] = splitzip(str)
% the text with the payload taken out, and the payload's bytes
data = [];
head = str;
tok = regexp(str, '"_ArrayZipData_":"([^"]*)"', 'tokens', 'once');
if (~isempty(tok))
    data = base64decode(tok{1});
    head = regexprep(str, '("_ArrayZipData_":")[^"]*"', '$1"');
    return
end
% savebj's debug output: _ArrayZipData_[$U#<count><byte><byte>...
tok = regexp(str, '_ArrayZipData_\[\$U#[UlmLMiI]<\d+>((?:<\d+>)*)', 'tokens', 'once');
if (~isempty(tok))
    data = uint8(str2double(regexp(tok{1}, '\d+', 'match')));
    head = regexprep(str, '(_ArrayZipData_\[\$U#)[UlmLMiI]<\d+>(?:<\d+>)*', '$1');
end
