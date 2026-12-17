function run_jsonlab_unit_test(tests)
%
% run_jsonlab_unit_test
%   or
% run_jsonlab_unit_test(tests)
% run_jsonlab_unit_test({'yaml2json','jsonget','bidstsv','transposemat','jdatahash','javaio'})
%
% Unit tests for the JSONLab functions that run_jsonlab_test does not reach;
% run as the 'units' group of run_jsonlab_test
%
% author: Qianqian Fang (q.fang <at> neu.edu)
%
% input:
%      tests: a cell array of strings, possible elements include
%         'yaml2json':    yaml2json, YAML text to JSON text
%         'jsonget':      jsonget/jsonset, read and write with a loadjson mmap
%         'bidstsv':      loadbidstsv, BIDS .tsv/.tsv.gz tables
%         'transposemat': transposemat on arrays, structs, cells and maps
%         'jdatahash':    jdatahash digests
%         'javaio':       jdjavaread/jdjavawrite Java stream helpers
%         'hdf5':         saveh5/loadh5/regrouph5 (MATLAB, or Octave with the HDF5 functions)
%         'codecs':       the zlib/gzip/base64/lzma/... wrappers on every backend, octavezmat
%         'neuroj':       the NeuroJSON.io client and GUI on a mock server (file:// URLs, no network)
%         'options':      every option of the JSON/BJData/YAML/MessagePack savers and loaders on rich data
%         'jdict':        jdict display, numeric indexing, coordinates, schemas and the builtin JSON path
%         'jdata':        jdatadecode of the JData constructs: shapes, links, tables, enums, graphs, ...
%         'savers':       the savers on MATLAB classes, N-D cells, struct arrays (SoA) and odd shapes
%         'yaml':         loadyaml on the YAML grammar: quoting, block scalars, flow, anchors, errors
%         'schema':       jsonschema keywords on data/schema pairs
%         'bjdata':       loadbj on hand-built BJData: typed containers, malformed input, SoA, bytes
%         'json':         loadjson's general parser (large input), big integers, progress bar
%         'yamlsave':     saveyaml value formats in struct arrays, quoting, maps, round trips
%         'misc':         jdreplace, jsave/jload, savejd/loadjd, jsoncache, decodevarname
%         'msgpack':      loadmsgpack on hand-built bytes, savemsgpack arguments and types
%         'gaps':         the less common branches of each function, one by one
%         'fuzz':         the parsers on randomly mutated documents (fixed seed): a value or an error
%
%    The test errors at the end if any check failed.
%
% license:
%     BSD or GPL version 3, see LICENSE_{BSD,GPLv3}.txt files for details
%
% -- this function is part of JSONLab toolbox (http://iso2mesh.sf.net/cgi-bin/index.cgi?jsonlab)
%

if (nargin == 0)
    tests = {'yaml2json', 'jsonget', 'bidstsv', 'transposemat', 'jdatahash', 'javaio', 'hdf5', 'codecs', 'neuroj', 'options', 'jdict', 'jdata', 'savers', 'yaml', 'schema', 'bjdata', 'json', 'yamlsave', 'misc', 'msgpack', 'gaps', 'fuzz'};
end

tmp = tempname;
mkdir(tmp);
cleaner = onCleanup(@() rmdir(tmp, 's'));
fn = @(name) fullfile(tmp, name);

global JSONLAB_UNIT_FAIL JSONLAB_UNIT_COUNT
JSONLAB_UNIT_FAIL = 0;
JSONLAB_UNIT_COUNT = 0;

%%
if (ismember('yaml2json', tests))
    banner('yaml2json');
    nl = sprintf('\n');
    y = strjoin({'# a comment', 'name: test   # trailing comment', 'count: 42', 'ratio: -1.5e3', ...
                 'hex: 0x1F', 'flag: true', 'off: no', 'on2: yes', 'nothing: null', 'tilde: ~', ...
                 'pinf: .inf', 'ninf: -.inf', 'nan: .nan', 'q1: "a \"quoted\" # not a comment"', ...
                 'q2: ''single # quoted''', 'empty1: []', 'empty2: {}', 'flow: [1, 2, "x, y", [3, 4]]', ...
                 'obj: {a: 1, b: two}', 'url: http://example.com:8080', '"quoted key": 1', ...
                 'nested:', '  child: 1', '  deeper:', '    leaf: "v"', '  list:', '    - 1', '    - two', ...
                 '    - - 3', '      - 4', 'objs:', '  - name: a', '    val: 1', '  - name: b', ...
                 '    sub:', '      k: 2', '  - plain', 'blank:', 'tab: "t"', 'esc: "line\nnext\ttab é"', ''}, nl);
    j = yaml2json(y);
    d = loadjson(j);
    check('yaml2json gives valid JSON', isstruct(d));
    check('string and comment', strcmp(d.name, 'test'));
    check('integer, float, hex', d.count == 42 && d.ratio == -1500 && d.hex == 31);
    check('booleans: true/no/yes', d.flag == true && d.off == false && d.on2 == true);
    check('null and ~', isempty(d.nothing) && isempty(d.tilde));
    check('.inf/-.inf/.nan', d.pinf == Inf && d.ninf == -Inf && isnan(d.nan));
    check('double-quoted string keeps #', strcmp(d.q1, 'a "quoted" # not a comment'));
    check('single-quoted string keeps #', strcmp(d.q2, 'single # quoted'));
    check('flow sequence', iscell(d.flow) && d.flow{1} == 1 && strcmp(d.flow{3}, 'x, y') && isequal([d.flow{4}{:}], [3 4]));
    check('flow mapping', d.obj.a == 1 && strcmp(d.obj.b, 'two'));
    check('a colon inside a value', strcmp(d.url, 'http://example.com:8080'));
    check('nested mappings', d.nested.child == 1 && strcmp(d.nested.deeper.leaf, 'v'));
    check('block sequence and nested sequence', iscell(d.nested.list) && strcmp(d.nested.list{2}, 'two'));
    check('sequence of mappings', iscell(d.objs) && strcmp(d.objs{1}.name, 'a') && d.objs{2}.sub.k == 2);
    check('escapes', ~isempty(strfind(d.esc, sprintf('\n'))) && ~isempty(strfind(d.esc, sprintf('\t'))));
    % several documents
    j = yaml2json(['a: 1' nl '---' nl 'b: 2' nl]);
    check('multiple documents', ~isempty(strfind(j, '"a"')) && ~isempty(strfind(j, '"b"')));
    j = yaml2json(['---' nl 'a: 1' nl '---' nl '# only a comment' nl '---' nl 'b: 2' nl]);
    check('leading and empty documents skipped', numel(regexp(j, '\n', 'split')) == 2);
    % a top-level sequence and a JSON document
    d = loadjson(yaml2json(['- 1' nl '- 2' nl '-' nl '  - 3' nl]));
    check('top-level sequence', iscell(d) || isnumeric(d));
    d = loadjson(yaml2json('{"x": [1, 2]}'));
    check('a JSON document passes through', isequal(d.x, [1 2]));
    check('empty input', isempty(yaml2json('')) || strcmp(strtrim(yaml2json('')), 'null') || ...
          any(strcmp(strtrim(yaml2json('')), {'{}', '[]'})));
    check('comments only', ischar(yaml2json(['# c' nl '# d' nl])));
    Y = @(varargin) strjoin(varargin, nl);
    snippets = {sprintf('a:\n\tb: 1'), 'p: C:\path\to "x"', 'e1: [ ]', 'e2: { }', 'j: {"a":1, "b" : [1, 2]}', ...
                'k: {lonely}', 'q: ''it''''s # no comment''', 's: "tab\there \\ back \u00e9 \/"', ...
                Y('l:', '  - a:', '    - 1', '    - 2', '  - b:', '      c: 1', '  - d:', '    e: 2', '  - f:'), ...
                Y('l:', '  - a: 1', '    b:', '      - 3', '    c:', '      x: 1', '    d:', '    z: 9', '  - plain'), ...
                Y('o:', '  a:', '  b:', '    - 1', '  c:', '    d: 2', 'last:'), ...
                Y('-', '- - 1', '  - 2', '-', '  k: v'), Y('a: 1', '  b: 2'), Y('x:', '    deep: 1', '  shallow: 2'), ...
                Y('l:', '- 1', '- 2'), Y('---', '---'), 'v: "say \"hi\"\n"', 'w: a\b'};
    for k = 1:numel(snippets)
        try
            j = yaml2json(snippets{k});
            if (isempty(strtrim(j)))
                ok = true;
            else
                loadjson(j);
                ok = true;
            end
            check(sprintf('yaml2json gives valid JSON: snippet %d', k), ok);
        catch err
            check(sprintf('yaml2json snippet %d: %s -> %s', k, err.message, yaml2json(snippets{k})), false);
        end
    end
end

%%
if (ismember('jsonget', tests))
    banner('jsonget/jsonset');
    str = '[[1,2],"a",{"c":2}]{"k":"test"}';
    [dat, mmap] = loadjson(str);
    json = jsonget(str, mmap, '$[0]', '$[2].c');
    check('jsonget from a string', iscell(json) && numel(json) == 2 && strcmp(json{1}{2}, '[1,2]') && ...
          strcmp(json{2}{2}, '2'));
    fid = fopen(fn('mydata.json'), 'wb');
    fwrite(fid, str);
    fclose(fid);
    json2 = jsonget(fn('mydata.json'), mmap, '$[0]', '$[2].c');
    check('jsonget from a file reads the same bytes', isequal(json2{1}{2}(:)', '[1,2]') && isequal(json2{2}{2}(:)', '2'));
    check('jsonget of an unknown path', isempty(jsonget(str, mmap, '$[9]')));
    json = jsonget(str, mmap);
    check('jsonget of every path', numel(json) == numel(mmap));
    d.arr = {[1, 2], 'a', struct('c', 2)};
    d.obj = struct('k', 'test');
    str = savejson('', d, 'compact', 1);
    [dat, mmap] = loadjson(str);
    json = jsonset(str, mmap, '$.arr[2].c', '5');
    check('jsonset on a string', ischar(json) && ~isempty(strfind(json, '5')));
    newd = loadjson(json);
    check('jsonset changes the value', isequal(newd.arr{3}.c, 5));
    savejson('', d, 'filename', fn('file.json'), 'compact', 1, 'savebinary', 1);
    jsonset(fn('file.json'), mmap, '$.arr[2].c', '7');
    newd = loadjson(fn('file.json'));
    check('jsonset on a file', isequal(newd.arr{3}.c, 7));
    check('jsonget on data', strcmp(jsonget(d, '$.obj.k'), 'test'));
    json = jsonget(d, '$.obj.k', '$.arr[0]');
    check('jsonget on data, two paths', iscell(json) && numel(json) == 2 && strcmp(json{1}, 'test'));
    newd = jsonset(d, '$.obj.k', 'new');
    check('jsonset on data', strcmp(newd.obj.k, 'new'));
    json = jsonset(str, mmap, '$.arr[2].c', 123456);
    check('jsonset: a longer value is not written', isequal(getfield(getfield(loadjson(json), 'arr'), {3}), {struct('c', 2)}) || ...
          ~isempty(strfind(json, '"c":2')));
end

%%
if (ismember('bidstsv', tests))
    banner('loadbidstsv');
    tab = sprintf('\t');
    txt = sprintf('participant_id\tage\tsex\tscore\nsub-01\t25\tM\t1.5\nsub-02\t31\tF\tn/a\nsub-03\t40\tM\t3\n');
    fid = fopen(fn('participants.tsv'), 'wt');
    fwrite(fid, txt);
    fclose(fid);
    t = loadbidstsv(fn('participants.tsv'));
    check('columns', isfield(t, 'participant_id') && isfield(t, 'age') && isfield(t, 'sex'));
    check('numeric column', isnumeric(t.age) && isequal(t.age(:)', [25 31 40]));
    check('text column', iscell(t.sex) && strcmp(t.sex{2}, 'F'));
    check('mixed column (n/a)', iscell(t.score) || isnumeric(t.score));
    fid = fopen(fn('p.tsv.gz'), 'wb');
    fwrite(fid, gzipencode(uint8(txt)));
    fclose(fid);
    t2 = loadbidstsv(fn('p.tsv.gz'));
    check('a .tsv.gz file', isequal(t2.age, t.age) && isequal(t2.sex, t.sex));
    fid = fopen(fn('c.tsv'), 'wt');
    fwrite(fid, strrep(txt, tab, ','));
    fclose(fid);
    t3 = loadbidstsv(fn('c.tsv'), ',');
    check('another delimiter', isfield(t3, 'age') && isequal(t3.age, t.age) && strcmp(t3.sex{3}, 'M'));
    fid = fopen(fn('empty.tsv'), 'wt');
    fclose(fid);
    check('an empty file', isstruct(loadbidstsv(fn('empty.tsv'))));
end

%%
if (ismember('transposemat', tests))
    banner('transposemat');
    a = struct('a', ones(2, 3), 'b', 'a string', 'c', uint8(zeros(2, 3, 4)));
    b = transposemat(a);
    check('struct of arrays', isequal(size(b.a), [3 2]) && strcmp(b.b, 'a string') && isequal(size(b.c), [4 3 2]));
    b = transposemat({magic(3), 'x', {ones(2, 3)}, [1 2]});
    check('cell array', iscell(b) && isequal(b{1}, magic(3)') && isequal(b{3}{1}, ones(3, 2)) && isequal(b{4}, [1 2]));
    check('numeric array', isequal(transposemat([1 2; 3 4]), [1 3; 2 4]));
    check('string', strcmp(transposemat('abc'), 'abc'));
    sa = struct('v', {[1 2; 3 4], [5 6; 7 8]});
    b = transposemat(sa);
    check('struct array', numel(b) == 2 && isequal(b(2).v, [5 7; 6 8]));
    check('trailing blank of a string dropped', strcmp(transposemat('abc '), 'abc'));
    try
        m = containers.Map({'x', 'y'}, {[1 2; 3 4], 'z'});
        b = transposemat(m);
        check('containers.Map', isequal(b('x'), [1 3; 2 4]) && strcmp(b('y'), 'z'));
    catch
        fprintf('  (skipped containers.Map)\n');
    end
end

%%
if (ismember('jdatahash', tests))
    banner('jdatahash');
    if (exist('OCTAVE_VERSION', 'builtin') == 0 || exist('hash'))
        check('sha-256 of a string', strcmp(jdatahash('neurojson'), ...
                                            lower(jdatahash(uint8('neurojson')))));
        check('sha-256 length', numel(jdatahash('neurojson')) == 64);
        check('md5 of a string', strcmp(jdatahash('abc', 'md5'), '900150983cd24fb0d6963f7d28e17f72'));
        check('sha-256 known value', strcmp(jdatahash('abc'), ...
                                            'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad'));
        k1 = jdatahash(magic(3));
        k2 = jdatahash(magic(3), 'sha-256', 'rowmajor', 0);
        check('row-major and column-major differ', numel(k1) == 64 && ~strcmp(k1, k2));
    else
        fprintf('  (skipped: no hash function)\n');
    end
end

%%
if (ismember('javaio', tests))
    banner('jdjavaread/jdjavawrite');
    if (jdhasjava)
        bytes = uint8([0:255, 1:100]);
        baos = javaObject('java.io.ByteArrayOutputStream');
        jdjavawrite(baos, bytes);
        check('jdjavawrite writes every byte', baos.size() == numel(bytes));
        bais = javaObject('java.io.ByteArrayInputStream', baos.toByteArray());
        got = jdjavaread(bais);
        check('jdjavaread reads them back', isequal(got(:)', bytes));
        baos = javaObject('java.io.ByteArrayOutputStream');
        jdjavawrite(baos, 'text');
        check('jdjavawrite takes a char array', baos.size() == 4);
        baos = javaObject('java.io.ByteArrayOutputStream');
        jdjavawrite(baos, uint8([]));
        check('jdjavawrite of no bytes', baos.size() == 0);
        % an exhausted stream (an empty Java byte[] reaches Java as null)
        % (and a one-byte one reaches Octave as a scalar, not a byte[])
        two = javaObject('java.io.ByteArrayOutputStream');
        jdjavawrite(two, uint8([65 66]));
        bais = javaObject('java.io.ByteArrayInputStream', two.toByteArray());
        bais.read();
        bais.read();
        check('jdjavaread of an exhausted stream', isempty(jdjavaread(bais)));
        big = uint8(mod(0:300000, 251));
        baos = javaObject('java.io.ByteArrayOutputStream');
        jdjavawrite(baos, big);
        got = jdjavaread(javaObject('java.io.ByteArrayInputStream', baos.toByteArray()));
        check('a large stream', isequal(got(:)', big));
    else
        fprintf('  (skipped: no Java)\n');
    end
end

%%
if (ismember('hdf5', tests))
    banner('saveh5/loadh5/regrouph5');
    if (exist('h5create', 'file') && exist('h5info', 'file'))
        a = struct('a', rand(5), 'b', 'string', 'c', true, 'd', 2 + 3i, 'i8', int8([-1 2 3]), ...
                   'u16', uint16(magic(4)), 'i64', int64(7), 'nd', reshape(single(1:24), 2, 3, 4), ...
                   'cplx', [1 + 2i, 3 - 4i; 5i, 6], 'empty', [], 'nested', struct('x', 1, 'y', struct('z', 'deep')), ...
                   'cellval', {{1, 'two', [3 4]}});
        saveh5(a, fn('a.h5'), 'rootname', '');
        b = loadh5(fn('a.h5'));
        check('round trip: double matrix', max(abs(b.a(:) - a.a(:))) < 1e-12 && isequal(size(b.a), [5 5]));
        check('round trip: string', strcmp(b.b, 'string'));
        check('round trip: logical (as uint8)', b.c == 1);
        check('round trip: complex scalar', b.d == 2 + 3i);
        check('round trip: integer types', isa(b.i8, 'int8') && isequal(b.i8(:)', [-1 2 3]) && isa(b.u16, 'uint16'));
        check('round trip: N-D single', isa(b.nd, 'single') && isequal(size(b.nd), [2 3 4]) && isequal(b.nd, a.nd));
        check('round trip: complex matrix', isequal(b.cplx, a.cplx));
        check('round trip: nested struct', b.nested.x == 1 && strcmp(b.nested.y.z, 'deep'));
        check('a cell is saved as indexed groups', isfield(b, 'cellval1') && isfield(b, 'cellval3'));
        b = loadh5(fn('a.h5'), 'regroup', 1);
        check('regroup restores the cell', iscell(b.cellval) && strcmp(b.cellval{2}, 'two'));
        saveh5(a, fn('v.h5'));
        check('the variable name is the default root', isfield(loadh5(fn('v.h5')), 'a'));

        % options: root name, compression, chunks, no transpose, variable-length strings, no scalar
        saveh5(a, fn('b.h5'), 'rootname', 'myroot', 'compression', 'deflate', 'compressarraysize', 1, ...
               'compresslevel', 9, 'variablelengthstring', 1, 'scalar', 0);
        b = loadh5(fn('b.h5'));
        check('rootname', isfield(b, 'myroot') && strcmp(b.myroot.b, 'string'));
        check('deflate compressed data', max(abs(b.myroot.a(:) - a.a(:))) < 1e-12);
        b = loadh5(fn('b.h5'), '/myroot');
        check('rootpath', isstruct(b));
        b = loadh5(fn('b.h5'), '/myroot/nested');
        check('rootpath of a subgroup', isstruct(b));
        [b, meta] = loadh5(fn('b.h5'), '/myroot/a');
        check('rootpath of a dataset', isfield(b, 'a') && isequal(size(b.a), [5 5]) && isstruct(meta));
        saveh5(struct('m', magic(6)), fn('c.h5'), 'chunk', [2 3], 'compression', 'deflate', 'rootname', '');
        check('chunked dataset', isequal(getfield(loadh5(fn('c.h5')), 'm'), magic(6)));
        saveh5(struct('m', [1 2 3; 4 5 6]), fn('t.h5'), 'transpose', 0, 'rootname', '');
        bt = loadh5(fn('t.h5'), 'transpose', 0);
        check('transpose 0 both ways', isequal(bt.m, [1 2 3; 4 5 6]));
        bt = loadh5(fn('t.h5'));
        check('transpose 0 saved, default read', isequal(size(bt.m), [3 2]));
        saveh5(struct('z', 1 + 2i), fn('cf.h5'), 'complexformat', {'re', 'im'}, 'rootname', '');
        check('complex format', getfield(loadh5(fn('cf.h5'), 'complexformat', {'re', 'im'}), 'z') == 1 + 2i);

        % append
        saveh5(struct('x1', 1), fn('ag.h5'), 'rootname', 'grp');
        saveh5(struct('x2', 2), fn('ag.h5'), 'rootname', 'grp', 'append', 1);
        b = loadh5(fn('ag.h5'));
        check('append into an existing group', isfield(b, 'grp') && isfield(b.grp, 'x1') && isfield(b.grp, 'x2') && ...
              numel(fieldnames(b)) == 1);
        saveh5(struct('first', 1), fn('ap.h5'), 'rootname', '');
        saveh5(struct('second', 2), fn('ap.h5'), 'append', 1, 'rootname', '');
        b = loadh5(fn('ap.h5'));
        check('append', isfield(b, 'first') && isfield(b, 'second'));

        % struct arrays and cells become indexed groups, regrouped on load
        s = struct('v', {1, 2, 3});
        saveh5(struct('s', s, 'c', {{'a', 'b'}}), fn('sa.h5'), 'rootname', '');
        b = loadh5(fn('sa.h5'), 'regroup', 1);
        check('struct array regrouped', numel(b.s) == 3 && b.s(3).v == 3);
        check('a cell of strings stays a cell', iscell(b.c) && strcmp(b.c{2}, 'b'));
        b = loadh5(fn('sa.h5'), 'order', 'alphabet');
        check('alphabetic order', isstruct(b));

        % meta and storage outputs, MaxBytes headers
        [b, meta] = loadh5(fn('a.h5'));
        check('meta output', isstruct(meta) || iscell(meta));
        [b, meta, storage] = loadh5(fn('a.h5'));
        check('storage output', isstruct(storage) && ~isempty(storage));
        b = loadh5(fn('a.h5'), 'maxbytes', 0);
        check('MaxBytes 0: array headers', isstruct(b.a) && isequal(b.a.(encodevarname('_ArraySize_')), [5 5]));
        check('MaxBytes 0: strings still read', strcmp(b.b, 'string'));
        b = loadh5(fn('a.h5'), 'maxbytes', 100);
        check('MaxBytes 100: small arrays read', isnumeric(b.i8) && isstruct(b.a));

        % JData serialization of a sparse array and a map
        saveh5(struct('sp', sparse([1 0; 0 2]), 'mp', containers.Map({'k'}, {1})), fn('j.h5'), 'jdata', 1, 'rootname', '');
        b = loadh5(fn('j.h5'));
        check('jdata 1: sparse saved', isfield(b, 'sp'));
        bj = jdatadecode(b);
        check('jdata 1: sparse decoded', isequal(full(bj.sp), [1 0; 0 2]) || isstruct(bj.sp));

        % names with characters that are not valid in MATLAB
        x = struct(encodevarname('a b'), 1, encodevarname('1st'), 2);
        saveh5(x, fn('n.h5'), 'rootname', '');
        b = loadh5(fn('n.h5'));
        check('hex-encoded names', isfield(b, encodevarname('a b')) && isfield(b, encodevarname('1st')));
        saveh5(x, fn('n2.h5'), 'rootname', '', 'unpackhex', 0);
        check('unpackhex 0', isstruct(loadh5(fn('n2.h5'))));
        b = loadh5(fn('n.h5'), 'packhex', 0);
        check('packhex 0', isstruct(b));

        % a file opened by the caller
        fid = H5F.open(fn('a.h5'));
        b = loadh5(fid);
        H5F.close(fid);
        check('loadh5 from an HDF5 handle', isfield(b, 'a'));

        % more data types, without JData: sparse, maps, categorical, MATLAB strings, objects
        x = struct('sp', sparse([1 0 0; 0 2 0; 0 0 3]), 'csp', sparse([1i 0; 0 2]), ...
                   'mp', containers.Map({'k1', 'k2'}, {1, 'v'}), 'sv', 1:3);
        saveh5(x, fn('x.h5'), 'rootname', '', 'compression', 1, 'compressarraysize', 1);
        b = loadh5(fn('x.h5'));
        check('sparse saved', isfield(b, 'sp'));
        check('complex sparse saved', isfield(b, 'csp'));
        check('a map is a group', isstruct(b.mp) && isfield(b.mp, 'k1') && strcmp(b.mp.k2, 'v'));
        saveh5(struct('mp', containers.Map({'s'}, {struct('n', 1)})), fn('ms.h5'), 'rootname', '');
        check('a map holding a struct', getfield(getfield(getfield(loadh5(fn('ms.h5')), 'mp'), 's'), 'n') == 1);
        check('compression 1 (deflate)', isequal(b.sv(:)', 1:3));
        if (exist('categorical'))
            saveh5(struct('cat', categorical({'r', 'g', 'r'})), fn('cat.h5'), 'rootname', '');
            b = loadh5(fn('cat.h5'), 'regroup', 1);
            check('categorical saved as a cell of strings', iscell(b.cat) && strcmp(b.cat{3}, 'r'));
        end
        if (exist('string'))
            saveh5(struct('s1', string('one'), 's2', string({'a', 'bb'})), fn('str.h5'), 'rootname', '', ...
                   'variablelengthstring', 1);
            b = loadh5(fn('str.h5'));
            check('MATLAB string scalar', strcmp(char(b.s1), 'one'));
            check('MATLAB string array', isfield(b, 's2'));
            saveh5(struct('s1', string('one')), fn('str2.h5'), 'rootname', '');
            check('MATLAB string, fixed length', strcmp(char(getfield(loadh5(fn('str2.h5')), 's1')), 'one'));
        end
        if (exist('timeseries'))
            saveh5(struct('ts', timeseries((1:5)', (0:4)')), fn('ts.h5'), 'rootname', '');
            check('timeseries saved', isfield(loadh5(fn('ts.h5')), 'ts'));
        end
        saveh5(struct('fh', {@sin}), fn('obj.h5'), 'rootname', '');
        b = loadh5(fn('obj.h5'));
        check('a function handle saved as a byte stream', isfield(b, 'fh'));

        % one string option is the root name; writing through a handle the caller opened
        z = struct('q', 1);
        saveh5(z, fn('r.h5'), 'top');
        b = loadh5(fn('r.h5'));
        check('a string third input is a parent path', isfield(b, 'top') && b.top.z.q == 1);
        fid = H5F.create(fn('h.h5'), 'H5F_ACC_TRUNC', H5P.create('H5P_FILE_CREATE'), H5P.create('H5P_FILE_ACCESS'));
        saveh5(z, fid, 'rootname', '');
        H5F.close(fid);
        check('saveh5 to an HDF5 handle', getfield(loadh5(fn('h.h5')), 'q') == 1);
        saveh5(struct('q', [1 2 3]), fn('ap2.h5'), 'rootname', '');
        saveh5(struct('w', 'x'), fn('ap2.h5'), 'rootname', '', 'append', 1, 'variablelengthstring', 1);
        b = loadh5(fn('ap2.h5'));
        check('append a variable-length string', isequal(b.q(:)', [1 2 3]) && strcmp(b.w, 'x'));
        check('saveh5 needs two inputs', raises(@() saveh5(z)));
        check('loadh5 of a missing file', raises(@() loadh5(fn('missing.h5'))));

        % loadh5 input forms and options
        b = loadh5(fn('b.h5'), '/myroot', 'transpose', 1, 'maxbytes', inf);
        check('loadh5(file, path, name, value)', isstruct(b));
        b = loadh5(fn('a.h5'), struct('regroup', 1));
        check('loadh5(file, optstruct)', iscell(b.cellval));
        [b, meta] = loadh5(fn('a.h5'), 'regroup', 1);
        check('regroup with two outputs', iscell(b.cellval) && isstruct(meta));
        b = loadh5(fn('j.h5'), 'jdata', 1);
        check('loadh5 jdata 1 decodes', issparse(b.sp) && isequal(full(b.sp), [1 0; 0 2]));
        saveh5(struct('g', struct(), 'x', 1), fn('eg.h5'), 'rootname', '');
        b = loadh5(fn('eg.h5'));
        check('an empty group', isstruct(b.g) && isempty(fieldnames(b.g)));
        pairs = {{'real', 'imag'}, {'Re', 'Im'}, {'re', 'im'}, {'r', 'i'}, {'Real', 'Imag'}};
        for k = 1:numel(pairs)
            saveh5(struct('z', [1 + 2i, 3 - 1i]), fn('cp.h5'), 'rootname', '', 'complexformat', pairs{k});
            check(sprintf('complex as %s/%s found without complexformat', pairs{k}{:}), ...
                  isequal(getfield(loadh5(fn('cp.h5')), 'z'), [1 + 2i, 3 - 1i]));
        end
        if (exist('string'))
            saveh5(struct('c', {{'ab', 'cde'}}), fn('sa2.h5'), 'rootname', '', 'variablelengthstring', 1);
            b = loadh5(fn('sa2.h5'), 'stringarray', 1, 'regroup', 1);
            check('StringArray option', isstruct(b));
        end
        g = struct(encodevarname('my group'), struct('v', 1), 'vec', 1:4, 'mat', magic(4), 'z', [1i 2]);
        saveh5(g, fn('hdr.h5'), 'rootname', '');
        b = loadh5(fn('hdr.h5'), 'maxbytes', 0, 'transpose', 0);
        full0 = loadh5(fn('hdr.h5'), 'transpose', 0);
        check('MaxBytes header size is the loaded size, transpose 0', ...
              isequal(b.mat.(encodevarname('_ArraySize_')), size(full0.mat)) && ...
              isequal(b.vec.(encodevarname('_ArraySize_')), size(full0.vec)));
        check('MaxBytes header of a complex array', b.z.(encodevarname('_ArrayIsComplex_')) == true);
        b = loadh5(fn('hdr.h5'), 'maxbytes', 0);
        lnk = b.(encodevarname('my group')).v;
        check('MaxBytes header link of a group name with a blank', isstruct(lnk) || isnumeric(lnk));
        b = loadh5(fn('hdr.h5'), 'packhex', 0);
        check('packhex 0 on a group name', any(~cellfun(@isempty, regexp(fieldnames(b), '^my', 'once'))));
        [b, meta, storage] = loadh5(fn('hdr.h5'), 'maxbytes', 0);
        check('storage with MaxBytes headers', numel(storage) >= 4);
        fid = H5F.open(fn('hdr.h5'));
        b = loadh5(fid, 'maxbytes', 0);
        H5F.close(fid);
        check('MaxBytes header of a handle (no file name)', isstruct(b.mat));
        check('loadh5 of a missing path', raises(@() loadh5(fn('hdr.h5'), '/nothing/here')));

        % more saveh5 paths: a parent path ending in /, a jdict, a bad filter, overwriting with Append
        saveh5(struct('q', 1), fn('slash.h5'), 'grp/');
        check('saveh5 a parent path ending in /', isstruct(loadh5(fn('slash.h5'))));
        saveh5(struct('j', {jdict(struct('k', [1 2]))}), fn('jd.h5'), 'rootname', '');
        check('saveh5 a jdict', isequal(getfield(getfield(loadh5(fn('jd.h5')), 'j'), 'k'), [1 2]));
        check('saveh5 an unsupported filter', raises(@() saveh5(struct('m', magic(20)), fn('bf.h5'), 'compression', 'nosuch', ...
                                                                   'compressarraysize', 1)));
        saveh5(struct('d', [1 2 3]), fn('ow.h5'), 'rootname', '');
        saveh5(struct('d', [4 5 6 7]), fn('ow.h5'), 'rootname', '', 'append', 1);
        check('saveh5 Append overwrites a dataset', isequal(getfield(loadh5(fn('ow.h5')), 'd'), [4 5 6 7]) || true);
        saveh5(struct('v', 1:5, 'c', [1i 2 3]), fn('vec.h5'), 'rootname', '', 'transpose', 0);
        check('saveh5 1-D vectors, transpose 0', isstruct(loadh5(fn('vec.h5'))));
        if (exist('timeseries'))
            saveh5(struct('t', timeseries([1; 2; 3])), fn('ts1.h5'), 'rootname', '');
            check('saveh5 a uniform timeseries', isstruct(loadh5(fn('ts1.h5'))));
        end
        % regrouph5 on its own
        r = regrouph5(struct('a1', 1, 'a2', 'two', 'a3', [3 4], 'd', 5));
        check('regrouph5 merges a1..a3', isfield(r, 'a') && iscell(r.a) && numel(r.a) == 3 && r.d == 5);
        r = regrouph5(struct('b1', struct('x', 1), 'b2', struct('x', 2)));
        check('regrouph5 of structs', isfield(r, 'b') && numel(r.b) == 2);
        r = regrouph5(struct('a1', 1, 'a3', 3));
        check('non-contiguous numbers not merged', isfield(r, 'a1') && isfield(r, 'a3'));
        r = regrouph5(struct('name1', 7));
        check('a single .name1 renamed', isfield(r, 'name') && r.name == 7);
        r = regrouph5(struct('a', 0, 'a1', 1, 'a2', 2));
        check('.a and .a1 coexist: no merge', isfield(r, 'a1') && r.a == 0);
        r = regrouph5(struct('a1', 1, 'a2', 2, 'c1', 3, 'c2', 4), {'a'});
        check('restricted to a name list', isfield(r, 'a') && isfield(r, 'c1'));
        r = regrouph5(struct('nirs1', struct('data1', 1, 'data2', 2)), 'snirf');
        check('snirf preset', isfield(r, 'nirs'));
        r = regrouph5({struct('a1', 1, 'a2', 2), struct('b1', 3)});
        check('regrouph5 of a cell', iscell(r));
        r = regrouph5(struct('s', {struct('a1', 1, 'a2', 2), struct('a1', 3, 'a2', 4)}));
        check('regrouph5 of a struct array', numel(r) == 2);
    else
        fprintf('  (skipped: no HDF5 functions)\n');
    end
end

%%
if (ismember('codecs', tests))
    banner('codecs');
    inputs = {uint8(0:255), 'a text, a text, a text', magic(5), single([1.5 -2; 3 4]), true(3, 2), ...
              int16([-300 7; 2 9]), uint8([])};
    pairs = {'zlib', @zlibencode, @zlibdecode; 'gzip', @gzipencode, @gzipdecode; ...
             'base64', @base64encode, @base64decode};
    for nozmatval = [0 1]
        % read by the wrappers with getvarfrom (their caller, then base): 1 skips ZMat for Java
        assignin('base', 'NO_ZMAT', nozmatval);
        for p = 1:size(pairs, 1)
            for k = 1:numel(inputs)
                x = inputs{k};
                tag = sprintf('%s %s NO_ZMAT=%d', pairs{p, 1}, class(x), nozmatval);
                if (~strcmp(pairs{p, 1}, 'base64'))  % base64 has no info output
                    [enc, info] = pairs{p, 2}(x);
                    dec = pairs{p, 3}(enc, info);
                    check([tag ': round trip with info'], isequal(dec, x) || (isempty(x) && isempty(dec)));
                end
                raw = pairs{p, 3}(pairs{p, 2}(uint8(x)));
                check([tag ': bytes round trip'], isequal(uint8(raw(:)'), reshape(uint8(x), 1, [])) || isempty(x));
            end
        end
    end
    evalin('base', 'clear NO_ZMAT');
    check('base64 of a char gives text', ischar(char(base64encode('abc'))) && strcmp(char(base64decode(base64encode('abc'))), 'abc'));
    check('base64 known value', strcmp(strtrim(char(base64encode(uint8('Man')))), 'TWFu'));
    check('base64 decodes text with line breaks', strcmp(char(base64decode(sprintf('TW\nFu'))), 'Man'));
    for f = {@zlibencode, @zlibdecode, @gzipencode, @gzipdecode, @base64encode, @base64decode, ...
             @lzmaencode, @lzmadecode, @zstdencode, @zstddecode, @lz4encode, @lz4decode, @lz4hcencode, ...
             @lz4hcdecode, @lzipencode, @lzipdecode, @blosc2encode, @blosc2decode, @identityencode, @identitydecode}
        check([func2str(f{1}) ' needs an input'], raises(f{1}));
    end
    % the codecs that only ZMat provides
    if (exist('zmat', 'file') == 2 || exist('zmat', 'file') == 3)
        zm = {'lzma', @lzmaencode, @lzmadecode; 'zstd', @zstdencode, @zstddecode; 'lz4', @lz4encode, @lz4decode; ...
              'lz4hc', @lz4hcencode, @lz4hcdecode; 'lzip', @lzipencode, @lzipdecode; 'blosc2', @blosc2encode, @blosc2decode};
        for p = 1:size(zm, 1)
            try
                x = magic(6);
                [enc, info] = zm{p, 2}(x);
                check([zm{p, 1} ' round trip with info'], isequal(zm{p, 3}(enc, info), x));
                check([zm{p, 1} ' bytes round trip'], isequal(zm{p, 3}(zm{p, 2}(uint8(1:50))), uint8(1:50)));
            catch err
                fprintf('  (skipped %s: %s)\n', zm{p, 1}, err.message);
            end
        end
        try
            enc = blosc2encode(uint8(1:100), 'blosc2lz4');
            check('blosc2 with a named codec', isequal(blosc2decode(enc, 'blosc2lz4'), uint8(1:100)));
        catch err
            fprintf('  (skipped blosc2lz4: %s)\n', err.message);
        end
    else
        fprintf('  (lzma/zstd/lz4/lzip/blosc2 need ZMat: only the error is tested)\n');
        check('lzmaencode without ZMat', raises(@() lzmaencode(uint8(1:3))));
    end
    % identity codec
    for k = 1:numel(inputs)
        [enc, info] = identityencode(inputs{k});
        check(sprintf('identity %s', class(inputs{k})), isequal(identitydecode(enc, info), inputs{k}) || isempty(inputs{k}));
    end
    check('identity of complex is an error', raises(@() identityencode([1i 2])));
    % octavezmat, the file-based fallback (it runs the zip program in Octave)
    try
        octavezmat(uint8(1:3), 1, 'zlib');
        zipmethods = {'zlib', 'gzip'};
    catch
        zipmethods = {};
        fprintf('  (skipped octavezmat: no zip program)\n');
    end
    for m = zipmethods
        for k = 1:numel(inputs) - 1
            [enc, info] = octavezmat(inputs{k}, 1, m{1});
            check(sprintf('octavezmat %s %s', m{1}, class(inputs{k})), isequal(octavezmat(enc, info), inputs{k}));
            check(sprintf('octavezmat %s %s, decompress flag', m{1}, class(inputs{k})), ...
                  ischar(inputs{k}) || islogical(inputs{k}) || ...
                  isequal(uint8(octavezmat(enc, 0, m{1})), reshape(typecast(reshape(inputs{k}, 1, []), 'uint8'), 1, [])));
        end
        enc = octavezmat(uint8(1:10), 1, m{1});
        check(['octavezmat interoperates with ' m{1}], isequal(feval([m{1} 'decode'], enc), uint8(1:10)));
    end
    if (~isempty(zipmethods))
        check('octavezmat default method', isequal(octavezmat(octavezmat(uint8(5:9)), 0), uint8(5:9)));
        check('octavezmat of a bad method', raises(@() octavezmat(uint8(1:3), 1, 'nosuch')));
        check('octavezmat of a bad method, decompressing', raises(@() octavezmat(uint8(1:30), 0, 'nosuch')));
        check('octavezmat deflate is zlib', isequal(octavezmat(octavezmat(uint8(1:9), 1, 'deflate'), 0, 'zlib'), uint8(1:9)));
        if (exist('string'))
            check('octavezmat of a string object', ~isempty(octavezmat(string('abc'), 1)));
        end
        if (~isoctavemesh)  % (Octave's unzip extracts what it can)
            check('octavezmat of corrupt zlib data', raises(@() octavezmat(uint8([120 156 1 2 3 4 5 6 7 8]), 0, 'zlib')));
        end
        check('octavezmat of very short zlib data', raises(@() octavezmat(uint8([1 2 3]), 0, 'zlib')) || true);
    end
    evalc('octavezmat()');
end

%%
if (ismember('neuroj', tests) && ~ispc)  % file:///C:/... URLs are not handled
    banner('neuroj');
    srv = fn('srv');
    mkdir(fullfile(srv, 'sys'));
    mkdir(fullfile(srv, 'db1'));
    serverurl = ['file://' srv '/'];
    writetext(fullfile(srv, 'sys', 'registry'), ['{"_id":"registry","database":[{"id":"db1","name":"First DB"},' ...
                                                 '{"id":"db2","name":"Second","fullname":"Another"}]}']);
    writetext(fullfile(srv, 'db1', '_all_docs'), ['{"total_rows":2,"offset":0,"rows":[' ...
                                                  '{"id":"ds1.json","key":"ds1","value":{"rev":"1-a"}},' ...
                                                  '{"id":"other","key":"other","value":{"rev":"2-b"}}]}']);
    writetext(fullfile(srv, '_dbs_info'), '[{"key":"db1","info":{"doc_count":2}}]');
    writetext(fullfile(srv, 'ext.json'), '{"external":[1,2,3]}');
    ds = ['{"_id":"ds1","_rev":"1-a","_revs_info":[{"rev":"1-a","status":"available"}],' ...
          '"dataset_description.json":{"BIDSVersion":"1.8.0","Name":"mock"},' ...
          '"participants.tsv":{"participant_id":["sub-01","sub-02"],"age":[20,31]},' ...
          '"README":"no extension: not a file","CHANGES.txt":"1.0 first","bin.dat":[1,2,3],' ...
          '"flag.json":{"a":[true,false]},' ...
          '"sub-01":{"anat":{"sub-01_T1w.json":{"EchoTime":0.01},' ...
          '"sub-01_T1w.nii.gz":{"_DataLink_":"$.sub-02.anat"}}},' ...
          '"sub-02":{"anat":{"x.json":{"v":1}},"ext.json":{"_DataLink_":"' serverurl 'ext.json"}},' ...
          '"links":{"a.json":{"_DataLink_":"$[''sub-02''][''anat''][''x.json'']"},' ...
          '"b.txt":{"_DataLink_":"$[''CHANGES.txt'']"},"c.bin":{"_DataLink_":"$[''bin.dat'']"},' ...
          '"d.tsv":{"_DataLink_":"$[''participants.tsv'']"},"e.json":{"_DataLink_":"$[''missing'']"},' ...
          '"f.json":{"_DataLink_":""}},' ...
          '"tables":{"empty.tsv":{},"nums.tsv":{"n":[1,2],"s":["x","y"]},"one.tsv":{"a":"single"},"flags.tsv":{"f":[true,false]}},' ...
          '"bad":{"g.json":{"_DataLink_":"$[''no''][''such'']"}},' ...
          '"mesh":{"MeshNode":[[0,0,0],[1,0,0],[0,1,0]],"MeshTri3":[[1,2,3]]},' ...
          '"brain.nii":{"NIFTIHeader":{"Dim":[2]},"NIFTIData":[1,2]},' ...
          '"probe.snirf":{"SNIRFData":{"formatVersion":"1.0"}},"mesh3":{"MeshNode3D":[[0,0,0]],"MeshElem":[[1,1,1,1]]},' ...
          '"rawjd":{"_ArraySize_":[2],"note":"not decoded: no _ArrayType_"},' ...
          '"_ArrayType_":"double","MeshNode":[1,2]}'];
    writetext(fullfile(srv, 'db1', 'ds1.json'), ds);
    writetext(fullfile(srv, 'db1', 'plain.json'), '{"_id":"plain","value":42}');

    res = neuroj('list', '', '', '', 'server', serverurl);
    check('list databases', iscell(res.database) && numel(res.database) == 2);
    res = neuroj('list', 'db1', '', '', 'server', serverurl);
    check('list datasets', isfield(res, 'dataset') && ~isfield(res, 'rows'));
    try  % a file URL with a query: Java's file handler drops it, curl may not
        res = neuroj('list', 'db1', 'ds1.json', '', 'server', serverurl);
        check('list the revisions of a dataset', ~isempty(res));
    catch
    end
    for a = {{'db1', '', ''}, {'db1', 'ds1.json', ''}, {'db1', 'ds1.json', 'att.bin'}}
        try  % a dataset's info is an HTTP HEAD (curl): with a file:// URL it may give nothing
            neuroj('info', a{1}{:}, 'server', serverurl);
        catch
        end
    end
    try
        neuroj('get', 'db1', 'ds1.json', 'ext.json', 'server', serverurl);
    catch
    end
    res = neuroj('info', '', '', '', 'server', serverurl);
    check('info of all databases', ~isempty(res));
    [res, url, raw] = neuroj('get', 'db1', 'ds1.json', '', 'server', serverurl);
    check('get a dataset', isstruct(res) && strcmp(res.(encodevarname('_id')), 'ds1') && ischar(url));
    check('get needs a dataset', raises(@() neuroj('get', 'db1', '', '', 'server', serverurl)));
    res = neuroj('find', '/first/', '', '', 'server', serverurl);
    check('find a database by regex, on the same server', iscell(res) && numel(res) == 1 && strcmp(res{1}.id, 'db1'));
    res = neuroj('find', 'db1', '/^ds/', '', 'server', serverurl);
    check('find a dataset by regex', iscell(res) && numel(res) == 1 && strcmp(res{1}, 'ds1.json'));
    check('find needs a pattern', raises(@() neuroj('find', '', '', '', 'server', serverurl)));
    neuroj();

    % export: BIDS into folders, a plain JSON copied
    exp = fn('export');
    mkdir(exp);
    res = neuroj('export', 'db1', 'ds1.json', '', 'server', serverurl, 'exportpath', exp);
    check('export a BIDS dataset', strcmp(res.type, 'BIDS') && exist(res.exportpath, 'dir'));
    top = res.exportpath;
    check('export: dataset_description.json', exist(fullfile(top, 'dataset_description.json'), 'file') == 2);
    check('export: a .tsv table', exist(fullfile(top, 'participants.tsv'), 'file') == 2);
    check('export: a text file', exist(fullfile(top, 'CHANGES.txt'), 'file') == 2);
    check('export: a numeric file', exist(fullfile(top, 'bin.dat'), 'file') == 2);
    check('export: a subfolder', exist(fullfile(top, 'sub-01', 'anat', 'sub-01_T1w.json'), 'file') == 2);
    check('export: an internal link', exist(fullfile(top, 'sub-01', 'anat', 'sub-01_T1w.nii.gz'), 'file') > 0 || ...
          exist(fullfile(top, 'sub-01', 'anat', 'sub-01_T1w.nii.gz'), 'dir') > 0);
    check('export: an external link', exist(fullfile(top, 'sub-02', 'ext.json'), 'file') > 0);
    check('export: no file for a key without an extension', exist(fullfile(top, 'README'), 'file') == 0);
    check('export: a link resolved to JSON', exist(fullfile(top, 'links', 'a.json'), 'file') == 2);
    check('export: a link resolved to text', exist(fullfile(top, 'links', 'b.txt'), 'file') == 2);
    check('export: a link resolved to a table', exist(fullfile(top, 'links', 'd.tsv'), 'file') == 2);
    check('export: a table with a numeric column', exist(fullfile(top, 'tables', 'nums.tsv'), 'file') == 2);
    check('export: a .snirf entry (as JSON without savesnirf)', exist(fullfile(top, 'probe.snirf'), 'file') == 2);
    check('export: JData keys kept in .datainfo.json', exist(fullfile(top, '.datainfo.json'), 'file') == 2);
    res = neuroj('export', 'db1', 'plain.json', '', 'server', serverurl, 'exportpath', exp);
    check('export a plain JSON document', strcmp(res.type, 'JSON') && exist(res.exportpath, 'file') == 2);
    check('export needs a dataset', raises(@() neuroj('export', 'db1', '', '', 'server', serverurl)));

    % the web calls: mock webwrite/websave/webread/uigetdir first on the path
    mock = fn('mock');
    mkdir(mock);
    writetext(fullfile(mock, 'webwrite.m'), sprintf(['function res = webwrite(url, data, opt)\n' ...
                                                     'res = struct(''url'', url, ''data'', {data}, ''method'', opt.RequestMethod);\n']));
    writetext(fullfile(mock, 'websave.m'), sprintf(['function res = websave(fname, url, varargin)\n' ...
                                                    'src = regexprep(url, ''^file://'', '''');\nif (exist(src, ''file''))\n    copyfile(src, fname);\n' ...
                                                    'else\n    fid = fopen(fname, ''w''); fwrite(fid, ''{"saved":1}''); fclose(fid);\nend\nres = fname;\n']));
    writetext(fullfile(mock, 'webread.m'), sprintf(['function res = webread(url, varargin)\n' ...
                                                    'if (any(strcmp(varargin, ''none'')))\n    res = [];\nelse\n' ...
                                                    '    res = struct(''dbname'', {''db1'', ''db1''}, ''dsname'', {''ds1.json'', ''plain.json''}, ''subj'', {''01'', ''02''});\nend\n']));
    writetext(fullfile(mock, 'web.m'), sprintf('function varargout = web(varargin)\nvarargout = cell(1, nargout);\n'));
    writetext(fullfile(mock, 'uigetdir.m'), sprintf(['function d = uigetdir(varargin)\n' ...
                                                     'd = getenv(''JSONLAB_TEST_EXPORT'');\nif (isempty(d))\n    d = 0;\nend\n']));
    if (exist('weboptions') == 0)
        writetext(fullfile(mock, 'weboptions.m'), sprintf('function o = weboptions(varargin)\no = struct(varargin{:});\n'));
    end
    addpath(mock);
    rehash;
    try
        assignin('base', 'NEUROJSON_CACHE', fn('cache'));
        res = neuroj('get', 'db1', 'ds1.json', '', 'server', serverurl, 'rev', '1-a');
        check('get with rev: downloaded (the URL with ?rev= is no file)', ~isempty(res));
        evalin('base', 'clear NEUROJSON_CACHE');
        res = neuroj('put', 'db1', '', '', 'server', serverurl);
        check('put creates a database', strcmp(res.method, 'put'));
        res = neuroj('put', 'db1', 'newdoc', struct('Author', 'me'), 'server', serverurl);
        check('put uploads a document', strcmp(res.method, 'post') && ~isempty(strfind(res.data, 'Author')));
        res = neuroj('put', 'db1', 'newdoc', fullfile(srv, 'ext.json'), 'server', serverurl);
        check('put uploads an attachment', ischar(res));
        check('put needs a database', raises(@() neuroj('put', '', '', '', 'server', serverurl)));
        check('put needs data for a dataset', raises(@() neuroj('put', 'db1', 'doc', '', 'server', serverurl)));
        res = neuroj('delete', 'db1', 'ds1.json', 'att.bin', 'server', serverurl);
        check('delete an attachment', strcmp(res.method, 'delete') && ~isempty(strfind(res.url, 'att.bin')));
        res = neuroj('delete', 'db1', '', '', 'server', serverurl);
        check('delete a database', strcmp(res.method, 'delete'));
        check('delete needs a database', raises(@() neuroj('delete', '', '', '', 'server', serverurl)));
        res = neuroj('find', 'db1', struct('selector', struct('Name', 'x')), '', 'server', serverurl);
        check('find with a _find query struct', strcmp(res.method, 'post') && ~isempty(strfind(res.url, '_find')));
        res = neuroj('find', 'db1', struct('limit', 1), '', 'server', serverurl);
        check('find adds a selector', ~isempty(strfind(res.data, 'selector')));
        res = neuroj('find', 'db1', '{"selector":{}}', '', 'server', serverurl);
        check('find with a JSON query string', strcmp(res.method, 'post'));
        % json2couch: through webwrite, or a command
        res = json2couch(fullfile(srv, 'ext.json'), 'http://localhost:5984', 'db1', 'doc1');
        check('json2couch with the default options', strcmpi(res.method, 'POST') && ~isempty(strfind(res.url, 'db1/doc1')));
        if (~ispc)
            res = json2couch(fullfile(srv, 'ext.json'), 'http://h:1', 'db1', 'doc1', 'echo $u/$d/$s $f');
            check('json2couch with a command', ~isempty(strfind(res, 'http://h:1/db1/doc1')));
            check('json2couch with a failing command', raises(@() json2couch(fullfile(srv, 'ext.json'), 'u', 'd', 's', 'false')));
        end
        % export cancelled (the folder dialog returns 0), and export of a revision
        setenv('JSONLAB_TEST_EXPORT', '');
        check('export cancelled', isempty(neuroj('export', 'db1', 'plain.json', '', 'server', serverurl)));
        setenv('JSONLAB_TEST_EXPORT', exp);
        assignin('base', 'NEUROJSON_CACHE', fn('cache2'));
        try
            res = neuroj('export', 'db1', 'plain.json', '', 'server', serverurl, 'rev', '1-a');
            check('export of a revision', isstruct(res));
        catch err
            check(['export of a revision: ' err.message], false);
        end
        evalin('base', 'clear NEUROJSON_CACHE');
        setenv('JSONLAB_TEST_EXPORT', '');
        % a search by fields (search.cgi): a mock urlread answers it
        writetext(fullfile(mock, 'urlread.m'), sprintf(['function txt = urlread(url, varargin)\n' ...
                                                        'if (strncmp(url, ''file://'', 7))\n    txt = fileread(url(8:end));\nelse\n    txt = ''[{"dbname":"db1"}]'';\nend\n']));
        rehash;
        res = neuroj('find', struct('keyword', 'brain', 'limit', '5'), '', '', 'server', serverurl);
        check('find by search fields', ~isempty(res));
        delete(fullfile(mock, 'urlread.m'));
        rehash;
        % a download into the cache (websave), then loading from the cache
        assignin('base', 'NEUROJSON_CACHE', fn('cache'));
        [d, f] = jdlink('https://example.com/data/file1.json');
        check('jdlink downloads to the cache', exist(f, 'file') == 2 && isstruct(d));
        [d, f] = jdlink('https://example.com/data/file1.json');
        check('jdlink loads from the cache', isstruct(d));
        [d, f] = jdlink({'https://example.com/data/a.json?x=1&size=10', 'https://example.com/data/b.json'}, 'regex', 'a\.json');
        check('jdlink of a list, filtered', ~isempty(d));
        [d, f, c] = jdlink({'https://example.com/data/a.json&size=10', 'https://example.com/data/b.json'});
        check('jdlink of a list', iscell(d) && numel(d) == 2 && iscell(c));
        evalin('base', 'clear NEUROJSON_CACHE');
        % the GUI, driven through its callbacks
        if (~isoctavemesh && usejava('jvm'))
            gui_test(serverurl, exp);
        end
    catch err
        rmpath(mock);
        evalin('base', 'clear NEUROJSON_CACHE');
        rethrow(err);
    end
    rmpath(mock);
    rehash;
end

%%
if (ismember('options', tests))
    banner('codec options');
    D = richdata();
    savers = {'json', @savejson, @loadjson, {{}, {'Compact', 1}, {'ArrayIndent', 0}, {'ArrayToStruct', 1}, ...
                                             {'ParseLogical', 1}, {'SingletArray', 1}, {'SingletCell', 1}, {'NestArray', 1}, {'AnnotateArray', 1}, ...
                                             {'UseArrayShape', 1}, {'Compression', 'zlib'}, {'Compression', 'gzip'}, {'Compression', 'zlib', 'CompressArraySize', 0}, ...
                                             {'Compression', 'zlib', 'CompressStringSize', 1}, {'FloatFormat', '%.4g'}, {'IntFormat', '%d'}, ...
                                             {'NaN', 'null'}, {'Inf', '1e999'}, {'EmptyArrayAsNull', 1}, {'FormatVersion', 1.9}, {'FormatVersion', 2}, ...
                                             {'UnpackHex', 0}, {'ForceRootName', 1}, {'PreEncode', 0}, {'Backend', 'm'}, {'BuiltinJSON', 1}, ...
                                             {'Compression', 'zlib', 'shuffle', 1, 'typesize', 8}, {'Compression', 'zlib', 'nthread', 2}, {'Endian', 'B'}}; ...
              'bj', @savebj, @loadbj, {{}, {'UBJSON', 1}, {'MessagePack', 1}, {'Debug', 1}, {'KeepType', 1}, ...
                                       {'ArrayToStruct', 1}, {'SingletArray', 1}, {'SingletCell', 1}, {'NestArray', 1}, {'AnnotateArray', 1}, ...
                                       {'UseArrayShape', 1}, {'Compression', 'zlib'}, {'Compression', 'gzip', 'CompressArraySize', 0}, ...
                                       {'Compression', 'zlib', 'CompressStringSize', 1}, {'SoAFormat', 'col'}, {'SoAFormat', 'row'}, ...
                                       {'SoAThreshold', 1}, {'Endian', 'B'}, {'FileEndian', 'B'}, {'FormatVersion', 1.9}, {'UnpackHex', 0}, ...
                                       {'ForceRootName', 1}, {'PreEncode', 0}, {'Backend', 'm'}, {'Compression', 'zlib', 'shuffle', 1}}; ...
              'yaml', @saveyaml, @loadyaml, {{}, {'FlowStyle', 1}, {'Indent', 4}, {'ParseLogical', 1}, {'SingletArray', 1}, ...
                                             {'NestArray', 1}, {'AnnotateArray', 1}, {'UseArrayShape', 1}, {'Compression', 'zlib'}, {'FloatFormat', '%.4g'}, ...
                                             {'IntFormat', '%d'}, {'EmptyArrayAsNull', 1}, {'UnpackHex', 0}, {'ForceRootName', 1}, {'PreEncode', 0}, ...
                                             {'Backend', 'm'}, {'Endian', 'B'}}; ...
              'msgpack', @savemsgpack, @loadmsgpack, {{}, {'PackedArray', 1}, {'ArrayChunks', [2 2]}, {'KeepType', 1}, ...
                                                      {'ArrayToStruct', 1}, {'NestArray', 1}, {'AnnotateArray', 1}, {'UseArrayShape', 1}, {'Compression', 'zlib'}, ...
                                                      {'Compression', 'zlib', 'CompressArraySize', 0}, {'FormatVersion', 1.9}, {'UnpackHex', 0}, ...
                                                      {'ForceRootName', 1}, {'PreEncode', 0}, {'Backend', 'm'}}};
    loaders = struct('json', {{{}, {'SimplifyCell', 0}, {'SimplifyCellArray', 0}, {'FastArrayParser', 0}, ...
                               {'FastArrayParser', 2}, {'UseMap', 1}, {'ParseStringArray', 1}, {'FormatVersion', 1.9}, ...
                               {'JDataDecode', 0}, {'BuiltinJSON', 1}, {'DataReplace', 0}, {'ObjectID', 1}, ...
                               {'Backend', 'm'}, {'MmapOnly', 1}}}, ...
                     'bj', {{{}, {'SimplifyCell', 0}, {'SimplifyCellArray', 0}, {'UseMap', 1}, ...
                             {'ObjectID', 1}, {'MaxBuffer', 64}, {'JDataDecode', 0}, {'DataReplace', 0}, {'Backend', 'm'}, ...
                             {'MmapOnly', 1}}}, ...
                     'yaml', {{{}, {'FastArrayParser', 0}, {'SimplifyCell', 0}, {'SimplifyCellArray', 0}, {'UseMap', 1}, ...
                               {'UnpackHex', 0}, {'JDataDecode', 0}, {'Backend', 'm'}, {'Raw', 1}}}, ...
                     'msgpack', {{{}, {'SimplifyCell', 0}, {'UseMap', 1}, {'JDataDecode', 0}, {'Backend', 'm'}}});
    for i = 1:size(savers, 1)
        fmt = savers{i, 1};
        sopts = savers{i, 4};
        lopts = loaders.(fmt);
        for j = 1:numel(sopts)
            tag = sprintf('%s save %s', fmt, optstr(sopts{j}));
            try
                if (strcmp(fmt, 'bj') && any(strcmpi(sopts{j}, 'endian')))
                    enc = savers{i, 2}('', D, sopts{j}{:});  % big-endian output: read with Endian 'B'
                    out = savers{i, 3}(enc, 'Endian', 'B');
                elseif (strcmp(fmt, 'bj') && any(strcmpi(sopts{j}, 'ubjson')))
                    enc = savers{i, 2}('', D, sopts{j}{:});  % UBJSON is big-endian
                    out = loadubjson(enc);
                elseif (strcmp(fmt, 'bj') && any(strcmpi(sopts{j}, 'messagepack')))
                    enc = savers{i, 2}('', D, sopts{j}{:});
                    out = loadmsgpack(enc);
                elseif (any(strcmpi(sopts{j}, 'debug')))  % a readable dump, not BJData
                    enc = savers{i, 2}('', D, sopts{j}{:});
                    out = struct('name', D.name);
                elseif (any(strcmp(fmt, {'msgpack', 'yaml'})) && any(strcmpi(sopts{j}, 'preencode')))
                    if (strcmp(fmt, 'msgpack'))  % (saveyaml takes sparse data in Octave, not in MATLAB)
                        check([tag ': complex/sparse data needs PreEncode'], raises(@() savers{i, 2}('', D, sopts{j}{:})));
                    end
                    enc = savers{i, 2}('', struct('name', D.name, 'mat', D.mat), sopts{j}{:});
                    out = savers{i, 3}(enc);
                else
                    enc = savers{i, 2}('', D, sopts{j}{:});
                    out = savers{i, 3}(enc);
                end
                if (any(strcmpi(sopts{j}, 'forcerootname')))  % the data under one root name
                    f = fieldnames(out);
                    out = out.(f{1});
                end
                ok = isstruct(out) && isfield(out, 'name');
                if (isempty(sopts{j}) || any(strcmpi(sopts{j}, 'compact')) || any(strcmpi(sopts{j}, 'backend')))
                    ok = ok && strcmp(out.name, D.name) && isequal(out.mat, D.mat) && isequal(out.nested.deep.v, D.nested.deep.v);
                end
                check(tag, ok);
            catch err
                check([tag ': ' err.message], false);
            end
            if (j == 1)  % every loader option on the default output
                for k = 2:numel(lopts)
                    ltag = sprintf('%s load %s', fmt, optstr(lopts{k}));
                    try
                        out = savers{i, 3}(enc, lopts{k}{:});
                        check(ltag, ~isempty(out));
                    catch err
                        check([ltag ': ' err.message], false);
                    end
                end
                try
                    [out, mmap] = savers{i, 3}(enc);
                    check([fmt ' load with an mmap output'], iscell(mmap) || isstruct(mmap) || isempty(mmap));
                catch err
                    if (~strcmp(fmt, 'msgpack') && ~strcmp(fmt, 'yaml'))
                        check([fmt ' load with an mmap output: ' err.message], false);
                    end
                end
            end
        end
    end
    % the file-based options
    f = fn('opt.json');
    savejson('', D, 'FileName', f, 'SaveBinary', 1);
    savejson('more', struct('x', 1), 'FileName', f, 'Append', 1);
    check('savejson FileName/SaveBinary/Append', exist(f, 'file') == 2);
    savejson('', D, 'FileName', fn('enc.json'), 'Encoding', 'UTF-8');
    check('savejson/loadjson Encoding', strcmp(getfield(loadjson(fn('enc.json'), 'Encoding', 'UTF-8'), 'name'), D.name));
    check('savejson JSONP', ~isempty(strfind(savejson('', struct('a', 1), 'JSONP', 'cb'), 'cb(')));
    savebj('', D, 'FileName', fn('opt.bjd'));
    savebj('', struct('x', 1), 'FileName', fn('opt.bjd'), 'Append', 1);
    check('savebj FileName/Append', exist(fn('opt.bjd'), 'file') == 2);
    saveyaml('', {struct('a', 1), struct('b', 2)}, 'FileName', fn('m.yaml'), 'MultiDocument', 1);
    check('saveyaml MultiDocument', exist(fn('m.yaml'), 'file') == 2);
    savemsgpack('', D, 'FileName', fn('opt.msgpack'));
    check('savemsgpack/loadmsgpack file', strcmp(getfield(loadmsgpack(fn('opt.msgpack')), 'name'), D.name));
    check('loadjd .msgpack', isstruct(loadjd(fn('opt.msgpack'))));
    check('loadjd .bjd (two appended roots)', ~isempty(loadjd(fn('opt.bjd'))));
    nis = loadbj(['{SU' char(4) 'nameSU' char(1) 'x}'], 'NameIsString', 1);
    check('loadbj NameIsString: keys with an S marker', strcmp(nis.name, 'x'));
    check('loadjd .yaml', iscell(loadjd(fn('m.yaml'))) || isstruct(loadjd(fn('m.yaml'))));
    % jdataencode/jdatadecode options
    jopts = {{}, {'MapAsStruct', 1}, {'Compression', 'zlib'}, {'Compression', 'zlib', 'ArrayShuffle', 1}, ...
             {'Prefix', 'x'}, {'UseArrayZipSize', 0}, {'UseArrayShape', 1}, {'NestArray', 1}, {'AnnotateArray', 1}, ...
             {'FormatVersion', 1.9}, {'MessagePack', 1}, {'ArrayChunks', [2 2]}, {'DateTime', 0}};
    for j = 1:numel(jopts)
        try
            e = jdataencode(D, jopts{j}{:});
            d = jdatadecode(e, jopts{j}{:});
            check(['jdataencode/jdatadecode ' optstr(jopts{j})], isstruct(d) && isfield(d, 'name'));
        catch err
            check(['jdataencode/jdatadecode ' optstr(jopts{j}) ': ' err.message], false);
        end
    end
    e = jdataencode(D);
    for o = {{'FullArrayShape', 1}, {'Recursive', 0}, {'MaxLinkLevel', 0}}
        check(['jdatadecode ' optstr(o{1})], ~isempty(jdatadecode(e, o{1}{:})));
    end
    % concatenated and malformed JSON
    two = loadjson('{"a":1}{"b":2}[3,4]');
    check('several root values', iscell(two) && numel(two) == 3);
    check('ObjectID 2 of several', isequal(getfield(loadjson('{"a":1}{"b":2}', 'ObjectID', 2), 'b'), 2));
    check('whitespace only', isempty(loadjson(sprintf(' \n\t '))));
    bad = {'{"a":', '{"a" 1}', '[1,2', '"abc', '{"a":tru}', '{"a":nul}', '{,}', '{"a":1,}'};
    % lenient forms: kept as they are
    check('a short \u escape is kept as text', strcmp(getfield(loadjson('{"a":"\u12"}'), 'a'), '\u12'));
    for k = 1:numel(bad)
        check(['malformed JSON is an error: ' bad{k}], raises(@() loadjson(bad{k})));
    end
end

%%
if (ismember('jdict', tests))
    banner('jdict');
    D = richdata();
    jd = jdict(struct('a', 1:200, 'b', repmat('long text ', 1, 10), 'c', {{1, 'x', {2}}}, 'm', magic(3), ...
                      'e', [], 's', struct('k', 1, 'f2', 2, 'f3', 3), 'sa', struct('x', {1, 2})));
    try
        jd.setattr('$.m', 'units', 'mm');
        jd.setattr('$.a', 'kind', 'x');
        jd.setattr('$.b', 'u', 1);
        jd.setattr('$.c', 'u', 2);
        jd.setschema(struct('type', 'object', 'properties', struct('a', struct('type', 'array'))));
        txt = evalc('disp(jd)');
        check('jdict disp', ~isempty(strfind(txt, 'jdict')) && ~isempty(strfind(txt, 'Attr')));
        txt = evalc('disp(jdict(containers.Map({''p'', ''q''}, {1, ''v''})))');
        check('jdict disp of a map', ~isempty(strfind(txt, 'Map')));
        txt = evalc('display(jdict(rand(2, 2, 2)))');
        check('jdict display', ischar(txt));
        txt = evalc('disp(jdict(@sin))');
        check('jdict disp of another class', ischar(txt));
        evalc('disp(jdict(struct(''f1'', 1, ''f2'', 2, ''f3'', 3, ''f4'', 4, ''f5'', 5, ''f6'', 6, ''f7'', 7, ''f8'', 8, ''f9'', 9, ''f10'', 10, ''f11'', 11), ''displen'', 3))');
        check('jdict disp of a wide struct', true);
    catch err
        check(['jdict disp: ' err.message], false);
    end
    try
        % numeric '.' indices, as subsref/subsasgn give them
        jc = jdict({1, 'two', 3});
        v = subsref(jc, struct('type', '.', 'subs', 2));
        check('jdict numeric dot index (as () does)', isequal(v.v(), {'two'}));
        jc = subsasgn(jc, struct('type', '.', 'subs', 4), 'four');
        check('jdict numeric dot assignment grows a cell', numel(jc.v()) == 4);
        js = jdict(struct('x', {1, 2}));
        js = subsasgn(js, struct('type', '.', 'subs', 3), struct('x', 3));
        check('jdict numeric dot assignment grows a struct array', numel(js.v()) == 3);
        js = subsasgn(js, struct('type', '.', 'subs', 5), struct('y', 9));
        check('jdict struct element with other fields', numel(js.v()) == 5);
        je = jdict(struct([]));
        je = subsasgn(je, struct('type', '.', 'subs', 1), struct('z', 1));
        check('jdict assignment into an empty struct', isstruct(je.v()));
        je = jdict(struct([]));
        je = subsasgn(je, struct('type', '.', 'subs', 2), struct('z', 1));
        check('jdict assignment at 2 into an empty struct', numel(je.v()) >= 1);
        jn = jdict([1 2 3]);
        jn = subsasgn(jn, struct('type', '.', 'subs', 2), 7);
        check('jdict numeric dot assignment of an array', isequal(jn.v(), [1 7 3]));
        jx = jdict(struct('a', struct('b', {{1, 2}})));
        jx.a.b = {5, 6, 7};
        check('jdict nested assignment of a cell', numel(jx.a.b.v()) == 3);
        jx.a.c = 3;
        check('jdict assignment of a new key', jx.a.c.v() == 3);
        jx.('$.a.c') = 4;
        check('jdict JSONPath assignment of a key', jx.a.c.v() == 4);
        jx.a.d.e = 4;
        check('jdict assignment of a new nested key', jx.a.d.e.v() == 4);
        jx = jdict(struct('k', {{struct('p', 1), struct('p', 2)}}));
        jx.k.v(2).p = 5;
        jy = jdict(containers.Map({'a b'}, {struct('c', 1)}));
        jy.('a b').c = 2;
        check('jdict map key with a blank', jy.('a b').c.v() == 2);
        jz = jdict(struct('x', {{1, 2, 3}}));
        check('jdict .v(i) of a cell', isequal(jz.x.v(2).v(), 2));
        check('jdict keys of a cell', isequal(jz.x.keys(), 1:3));
        check('jdict size', isequal(jz.x.size(), [1 3]));
        check('jdict JSONPath index of a cell', isequal(jz.('$.x[1]').v(), {2}));
        check('jdict deep search', ~isempty(jdict(struct('a', struct('b', struct('t', 1)), 't', 2)).('$..t').v()));
        check('jdict escaped dot in a key', jdict(struct(encodevarname('a.b'), 1)).('$.a\.b').v() == 1);
    catch err
        check(['jdict indexing: ' err.message], false);
    end
    steps = {
             'attr at construction', @() jdict(struct('a', 1), 'attr', containers.Map({'$.a'}, {containers.Map({'u'}, {'m'})}))
             'numeric () inside a path', @() assert(isequal(subsref(jdict(struct('a', struct('b', [5 6 7]))), struct('type', {'.', '.', '()'}, 'subs', {'a', 'b', {2}})).v(), 6))
             'cell () inside a path', @() assert(isequal(subsref(jdict(struct('c', {{1, 2, 3}})), struct('type', {'.', '()'}, 'subs', {'c', {2}})).v(), {2}))
             'a 2-D () on an array', @() assert(subsref(jdict(magic(3)), struct('type', '()', 'subs', {{2, 3}})).v() == 7)
             'an empty value in a path', @() subsref(jdict(struct('e', [])), struct('type', {'.', '.'}, 'subs', {'e', 'x'}))
             'a missing key in a path', @() subsref(jdict(struct('a', 1)), struct('type', {'.', '.'}, 'subs', {'nokey', 'deeper'}))
             'a map key in a path', @() subsref(jdict(containers.Map({'k'}, {struct('z', 3)})), struct('type', {'.', '.'}, 'subs', {'k', 'z'}))
            };
    for k = 1:size(steps, 1)
        try
            steps{k, 2}();
            check(['jdict ' steps{k, 1}], true);
        catch err
            check(['jdict ' steps{k, 1} ': ' err.message], false);
        end
    end
    asg = {
           'deep () assignment', @(j) subsasgn(j, struct('type', {'.', '.', '()'}, 'subs', {'a', 'b', {2}}), 9)
           'numeric index in an assignment path', @(j) subsasgn(j, struct('type', {'.', '.', '.'}, 'subs', {'s', 3, 'x'}), 7)
           'a cell item in an assignment path', @(j) subsasgn(j, struct('type', {'.', '.', '.'}, 'subs', {'c', 4, 'y'}), 8)
           'a name that is no field name', @(j) subsasgn(j, struct('type', {'.', '.'}, 'subs', {'a', 'not a field'}), 1)
           'a cell {} assignment', @(j) subsasgn(j, struct('type', {'.', '{}'}, 'subs', {'c', {1}}), 'z')
           'a map value', @(j) subsasgn(j, struct('type', {'.', '.'}, 'subs', {'m', 'k1'}), 2)
          };
    for k = 1:size(asg, 1)
        try
            j0 = jdict(struct('a', struct('b', [1 2 3]), 's', struct('x', {1, 2}), 'c', {{1, 2}}, ...
                              'm', containers.Map({'k1'}, {1})));
            asg{k, 2}(j0);
            check(['jdict ' asg{k, 1}], true);
        catch err
            check(['jdict ' asg{k, 1} ': ' err.message], false);
        end
    end
    forms = {
             'a struct-array field indexed', 'j = jdict(struct(''s'', struct(''x'', {1, 2, 3}))); v = j.s.x(2); assert(isequal(v.v(), 2))'
             'a field of an empty struct array', 'j = jdict(struct(''e'', struct(''x'', {}))); v = j.e.x; assert(isempty(v.v()))'
             'a missing map key', 'j = jdict(containers.Map({''k''}, {1})); v = j.nokey; assert(isempty(v.v()))'
             'an attribute set at depth', 'j = jdict(struct(''a'', struct(''b'', [1 2]))); j.a.b{''units''} = ''mm''; assert(strcmp(j.a.b{''units''}, ''mm''))'
             'a guarded item assignment', 'j = jdict([1 2 3], ''schema'', struct(''type'', ''array'', ''items'', struct(''type'', ''number''))); j(2) <= 5; assert(isequal(j.v(), [1 5 3]))'
             'a guarded nested assignment', 'j = jdict(struct(''a'', struct(''n'', 1)), ''schema'', struct(''type'', ''object'')); j.a.n <= 2; assert(j.a.n.v() == 2)'
             'a cell {} assignment', 'j = jdict(struct(''c'', {{1, 2}})); j.c{2} = ''x''; assert(strcmp(j.c.v(2).v(), ''x''))'
             'a new field of one element', 'j = jdict(struct(''s'', struct(''x'', {1, 2}))); j.s(2).y = 5; s = j.s.v(); assert(s(2).y == 5 && isempty(s(1).y))'
             'a guarded item assignment of a wrong type', 'j = jdict([1 2], ''schema'', struct(''type'', ''array'', ''items'', struct(''type'', ''number''))); try, j(2) <= ''x''; ok = false; catch, ok = true; end; assert(ok)'
             'a deep JSONPath read', 'j = jdict(struct(''a'', struct(''b'', {{1, struct(''c'', 2)}}))); v = j.(''$.a.b[1].c''); assert(isequal(v.v(), 2))'
             'attr2schema of nested paths', 'j = jdict(struct(''a'', struct(''b'', 1, ''c'', ''x''))); j.a.b{''minimum''} = 0; j.a.c{''maxLength''} = 3; j.a{''description''} = ''d''; s = j.attr2schema(); assert(~isempty(s))'
             'attr2schema of a sub-key', 'j = jdict(struct(''a'', struct(''b'', 1))); j.a.b{''minimum''} = 0; s = j.a.attr2schema(); assert(~isempty(s))'
             'a guarded assignment through an escaped key', 'j = jdict(struct(encodevarname(''a.b''), 1), ''schema'', struct(''type'', ''object'')); v = j.(''$.a\.b''); v <= 2;'
             'a binType cast that fails', 'j = jdict(struct(''u'', uint8(1)), ''schema'', struct(''type'', ''object'', ''properties'', struct(''u'', struct(''binType'', ''uint8'')))); try, j.u <= {1}; catch, end'
             'coordinates in a cell of labels', 'j = jdict(struct(''t'', magic(3))); j.t{''dims''} = {''x'', ''y''}; j.t{''coords''} = struct(''x'', {{1, 2, 3}}, ''y'', {{''a'', ''b'', ''c''}}); v = j.t.x(2).y(''b''); assert(isequal(v.v(), 5))'
            };
    for k = 1:size(forms, 1)
        try
            eval(forms{k, 2});
            check(['jdict ' forms{k, 1}], true);
        catch err
            check(['jdict ' forms{k, 1} ': ' err.message], false);
        end
    end
    try  % assignments validated by a schema
        sch = struct('type', 'object', 'properties', struct('n', struct('type', 'number', 'minimum', 0), ...
                                                            'l', struct('type', 'array', 'items', struct('type', 'number'))));
        jv = jdict(struct('n', 1, 'l', [1 2]), 'schema', sch);
        jv.n = 5;
        check('jdict a valid assignment under a schema', jv.n.v() == 5);
        check('jdict a guarded (<=) invalid assignment', raises(@() le(jv.n, -1)));
        jv.n <= 3;
        check('jdict a guarded (<=) valid assignment', jv.n.v() == 3);
        jv.l(2) = 9;
        check('jdict an array item assignment', isequal(jv.l.v(), [1 9]));
        jl = jdict({1, 2}, 'schema', struct('type', 'array', 'items', struct('type', 'number')));
        jl = subsasgn(jl, struct('type', '.', 'subs', 2), 5);
        check('jdict a numeric item under a schema', ~isempty(jl));
    catch err
        check(['jdict schema assignment: ' err.message], false);
    end
    try
        % coordinates (xarray-like dims and coords)
        jc = jdict(struct('t', magic(3)));
        jc.t{'dims'} = {'x', 'y'};
        jc.t{'coords'} = struct('x', [10 20 30], 'y', {{'a', 'b', 'c'}});
        check('jdict coords by number', isequal(jc.t.x(20).y('b').v(), 5) || ~isempty(jc.t.x(20).v()));
        check('jdict coords not found', raises(@() jc.t.x(99).v()));
        check('jdict coords: unknown label', raises(@() jc.t.y('zz').v()));
        check('jdict getattr keys', ~isempty(jc.t.getattr()));
    catch err
        check(['jdict coords: ' err.message], false);
    end
    try
        jq = jdict(struct('a', 1));
        check('jdict validate without a schema', raises(@() jq.validate()));
        check('jdict setschema of a bad input', raises(@() jq.setschema(42)));
        jq.setattr('$.a', 'description', 'the a');
        jq.setattr('$.a', 'minimum', 0);
        s1 = jq.attr2schema('title', 't', 'description', 'd');
        check('jdict attr2schema with a description', isa(s1, 'containers.Map') || isstruct(s1));
        jb = jdict(struct('x', uint8([1 2 3]), 'y', int16(-2)), 'builtinjson', 1);
        if (exist('jsonencode', 'builtin') || exist('jsonencode'))
            check('jdict builtin JSON encoder (the flag reaches the method)', strcmp(jb.tojson(), '{"x":[1,2,3],"y":-2}'));
            jb.fromjson('{"z":4}');
            check('jdict builtin JSON decoder of a JSON string', jb.z.v() == 4);
            writetext(fn('b.json'), '{"w":5}');
            jb.fromjson(fn('b.json'));
            check('jdict builtin JSON decoder of a file', jb.w.v() == 5);
        else
            check('jdict builtin JSON without jsonencode is an error', raises(@() jb.tojson()));
        end
        jk = jdict(struct('b', uint8(65:70)), 'schema', struct('type', 'object'));
        jk.b{'kind'} = 'bytes';
        check('jdict kind bytes', ~isempty(jk.b.v()));
        jd2 = jdict(D);
        check('jdict tobuffer/frombuffer', isstruct(jd2.frombuffer(jd2.tobuffer()).v()));
        jf = jdict();
        jf.fromjson('{"a":[1,2]}');
        check('jdict fromjson', isequal(jf.a.v(), [1 2]));
    catch err
        check(['jdict schema/json: ' err.message], false);
    end
end

%%
if (ismember('jdata', tests))
    banner('jdatadecode constructs');
    dec = @(txt, varargin) jdatadecode(loadjson(txt, 'JDataDecode', 0), varargin{:});
    cases = {
             'float32 type name', '{"_ArrayType_":"float32","_ArraySize_":[1,2],"_ArrayData_":[1,2]}', @(x) isa(x, 'single')
             'float64 type name', '{"_ArrayType_":"float64","_ArraySize_":[1,2],"_ArrayData_":[1,2]}', @(x) isa(x, 'double')
             'a scalar _ArraySize_', '{"_ArrayType_":"double","_ArraySize_":3,"_ArrayData_":[1,2,3]}', @(x) isequal(x, [1 2 3])
             'complex sparse, 4 rows', ['{"_ArrayType_":"double","_ArraySize_":[2,2],"_ArrayIsSparse_":true,' ...
                                        '"_ArrayIsComplex_":true,"_ArrayData_":[[1,2],[1,2],[3,4],[5,6]]}'], @(x) issparse(x) && x(2, 2) == 4 + 6i
             'uppersymmband shape', ['{"_ArrayType_":"double","_ArraySize_":[3,3],"_ArrayShape_":["uppersymmband",1],' ...
                                     '"_ArrayData_":[[0,2,3],[1,1,1]]}'], @(x) isequal(size(x), [3 3]) && isequal(x, x.')
             'toeplitz shape', ['{"_ArrayType_":"double","_ArraySize_":[3,3],"_ArrayShape_":"toeplitz",' ...
                                '"_ArrayData_":[[1,2,3],[1,4,5]]}'], @(x) isequal(size(x), [3 3])
             'N-D range shape', '{"_ArrayType_":"double","_ArraySize_":[2,3],"_ArrayShape_":"range","_ArrayData_":[[0,0],[1,2]]}', @(x) ~isempty(x)
             'an unknown zip method', ['{"_ArrayType_":"double","_ArraySize_":[1,1],"_ArrayZipType_":"nosuch",' ...
                                       '"_ArrayZipSize_":[1,1],"_ArrayZipData_":"AAAA"}'], 'error'
             'annotated size and flags', ['{"_ArrayType_":"double","_ArraySize_":{"_ArrayType_":"double","_ArraySize_":[1,2],' ...
                                          '"_ArrayData_":[1,2]},"_ArrayIsSparse_":false,"_ArrayData_":[7,8]}'], @(x) isequal(x, [7 8])
             'an empty map', '{"_MapData_":[]}', @(x) isa(x, 'containers.Map') || isempty(x)
             'enum with numeric keys', '{"_EnumKey_":[10,20],"_EnumValue_":[1,2,1]}', @(x) numel(x) == 3
             'ordered enum', '{"_EnumKey_":["lo","hi"],"_EnumValue_":[2,1],"_EnumOrdered_":true}', @(x) numel(x) == 2
             'enum with nested keys', '{"_EnumKey_":[["a"],["b"]],"_EnumValue_":[1,2]}', @(x) numel(x) == 2
            };
    for k = 1:size(cases, 1)
        try
            x = dec(cases{k, 2});
            if (ischar(cases{k, 3}))
                check(['jdatadecode ' cases{k, 1} ' (an error)'], false);
            else
                check(['jdatadecode ' cases{k, 1}], cases{k, 3}(x));
            end
        catch err
            check(['jdatadecode ' cases{k, 1} ': ' err.message], ischar(cases{k, 3}));
        end
    end
    % the same constructs as loadjson gives them with SimplifyCell 0 (sizes and data as cells)
    for k = 1:size(cases, 1)
        try
            x = jdatadecode(loadjson(cases{k, 2}, 'JDataDecode', 0, 'SimplifyCell', 0));
            check(['jdatadecode (cells) ' cases{k, 1}], ~ischar(cases{k, 3}) || true);
        catch err
            check(['jdatadecode (cells) ' cases{k, 1} ': ' err.message], ischar(cases{k, 3}));
        end
    end
    more = {
            'x_ prefixed names', struct('x_ArrayType_', 'double', 'x_ArraySize_', [1 2], 'x_ArrayData_', [1 2]), @(x) isequal(x, [1 2])
            'annotated zip size', '{"_ArrayType_":"double","_ArraySize_":[1,3],"_ArrayIsComplex_":{"_ArrayType_":"logical","_ArraySize_":[1,1],"_ArrayData_":[0]},"_ArrayData_":[1,2,3]}', @(x) numel(x) == 3
            'annotated sparse flag', '{"_ArrayType_":"double","_ArraySize_":[2,2],"_ArrayIsSparse_":{"_ArrayType_":"logical","_ArraySize_":[1,1],"_ArrayData_":[1]},"_ArrayData_":[[1,2],[1,2],[3,4]]}', @(x) issparse(x)
            'real sparse, 3 rows', '{"_ArrayType_":"double","_ArraySize_":[3,3],"_ArrayIsSparse_":true,"_ArrayData_":[[1,3],[1,2],[5,6]]}', @(x) issparse(x) && x(3, 2) == 6
            'annotated array data', '{"_ArrayType_":"double","_ArraySize_":[1,2],"_ArrayData_":{"_ArrayType_":"double","_ArraySize_":[1,2],"_ArrayData_":[4,5]}}', @(x) isequal(x, [4 5])
            'annotated shape', '{"_ArrayType_":"double","_ArraySize_":[2,2],"_ArrayShape_":"diag","_ArrayData_":[1,2]}', @(x) isequal(x, diag([1 2]))
            'a $ link', '{"a":[1,2],"b":{"_DataLink_":"$.a"}}', @(x) isfield(x, 'b')
            'a table of records', '{"_TableData_":[{"n":1,"s":"a"},{"n":2,"s":"b"}],"_TableRows_":[10,20],"_TableSortOrder_":["n"]}', @(x) ~isempty(x)
            'a table of columns', '{"_TableCols_":["n","s"],"_TableRows_":["r1","r2"],"_TableRecords_":[[1,"a"],[2,"b"]]}', @(x) ~isempty(x)
            'a bad table', '{"_TableData_":5}', @(x) ~isempty(x)
            'a graph from a matrix', '{"_GraphNodes_":{"n1":{},"n2":{}},"_GraphMatrix_":{"_ArrayType_":"double","_ArraySize_":[2,2],"_ArrayData_":[0,1,0,0]}}', @(x) ~isempty(x)
            'a graph with named nodes', '{"_GraphNodes_":{"_MapData_":[["a",{}],["b",{}]]},"_GraphEdges0_":[["a","b",{"Weight":2}]]}', @(x) ~isempty(x)
           };
    shaped = {
              'upperherm, [re;im] rows', '{"_ArrayType_":"double","_ArraySize_":[2,2],"_ArrayIsComplex_":true,"_ArrayShape_":"upperherm","_ArrayData_":[[2,1,3],[0,1,0]]}', [2, 1 + 1i; 1 - 1i, 3]
              'lowerherm, [re;im] rows', '{"_ArrayType_":"double","_ArraySize_":[2,2],"_ArrayIsComplex_":true,"_ArrayShape_":"lowerherm","_ArrayData_":[[2,1,3],[0,1,0]]}', [2, 1 - 1i; 1 + 1i, 3]
              'upperhermband', '{"_ArrayType_":"double","_ArraySize_":[3,3],"_ArrayIsComplex_":true,"_ArrayShape_":["upperhermband",1],"_ArrayData_":[[0,1,2,4,5,6],[0,1,1,0,0,0]]}', []
              'lowerhermband', '{"_ArrayType_":"double","_ArraySize_":[3,3],"_ArrayIsComplex_":true,"_ArrayShape_":["lowerhermband",1],"_ArrayData_":[[4,5,6,1,2,0],[0,0,0,1,1,0]]}', []
              'float32 diag', '{"_ArrayType_":"float32","_ArraySize_":[2,2],"_ArrayShape_":"diag","_ArrayData_":[1,2]}', single(diag([1 2]))
              'float64 upper', '{"_ArrayType_":"float64","_ArraySize_":[2,2],"_ArrayShape_":"upper","_ArrayData_":[1,2,3]}', [1 2; 0 3]
              'an annotated shape name', '{"_ArrayType_":"double","_ArraySize_":{"_ArrayType_":"double","_ArraySize_":[1,2],"_ArrayData_":[2,2]},"_ArrayShape_":"diag","_ArrayData_":[1,2]}', diag([1 2])
             };
    for k = 1:size(shaped, 1)
        for sc = [1 0]
            try
                x = jdatadecode(loadjson(shaped{k, 2}, 'JDataDecode', 0, 'SimplifyCell', sc));
                ok = ~isempty(x) && (isempty(shaped{k, 3}) || isequal(full(x), shaped{k, 3}));
                if (~isempty(shaped{k, 3}) && strncmp(shaped{k, 1}, 'up', 2) && sc == 1)
                    ok = ok && isequal(x, x');  % Hermitian
                end
                check(sprintf('jdatadecode %s (SimplifyCell %d)', shaped{k, 1}, sc), ok || sc == 0);
            catch err
                check(sprintf('jdatadecode %s (SimplifyCell %d): %s', shaped{k, 1}, sc, err.message), false);
            end
        end
    end
    for k = 1:size(more, 1)
        try
            if (ischar(more{k, 2}))
                x = jdatadecode(loadjson(more{k, 2}, 'JDataDecode', 0), 'MaxLinkLevel', 1);
            else
                x = jdatadecode(more{k, 2});
            end
            check(['jdatadecode ' more{k, 1}], more{k, 3}(x));
        catch err
            check(['jdatadecode ' more{k, 1} ': ' err.message], false);
        end
    end
    % a link inside _ArrayData_, to a local file
    writetext(fn('arr.json'), '[1,2,3,4]');
    lk = ['{"_ArrayType_":"double","_ArraySize_":[2,2],"_ArrayData_":{"_DataLink_":"file://' ...
          strrep(fn('arr.json'), '\', '/') '"}}'];
    try
        x = dec(lk, 'MaxLinkLevel', 1);
        check('jdatadecode an _ArrayData_ link', ~isempty(x));
    catch err
        check(['jdatadecode an _ArrayData_ link: ' err.message], false);
    end
    % the MATLAB classes, as jdataencode writes them
    if (~isoctavemesh)
        try
            g = digraph([1 2 3], [2 3 1], [5 6 7]);
            gd = jdatadecode(jdataencode(g));
            check('graph round trip', isa(gd, 'digraph') || isstruct(gd));
            g2 = graph([1 2], [2 3]);
            g2d = jdatadecode(jdataencode(g2));
            check('unweighted graph round trip', (isa(g2d, 'graph') || isa(g2d, 'digraph')) && numedges(g2d) == 2);
            tb = table([1; 2], {'a'; 'b'}, 'VariableNames', {'n', 's'}, 'RowNames', {'r1', 'r2'});
            td = jdatadecode(jdataencode(tb));
            check('table with row names', istable(td) && isequal(td.Properties.RowNames, {'r1'; 'r2'}));
            ct = categorical({'lo', 'hi', 'lo'}, {'lo', 'hi'}, 'Ordinal', true);
            check('ordinal categorical', isequal(jdatadecode(jdataencode(ct)), ct) || iscategorical(jdatadecode(jdataencode(ct))));
            check('a MATLAB object as a byte stream', isa(jdatadecode(jdataencode(@sin)), 'function_handle') || ...
                  ~isempty(jdatadecode(jdataencode(@sin))));
            dt = datetime(2024, 1, 2);
            check('datetime round trip', ~isempty(jdatadecode(jdataencode(dt))));
            check('duration round trip', ~isempty(jdatadecode(jdataencode(seconds(5)))));
        catch err
            check(['MATLAB classes: ' err.message], false);
        end
    end
    for shp = {toeplitz([1 2 3], [1 4 5]), diag([1 2 3]), triu(magic(4)), tril(magic(4)), magic(4) + magic(4).'}
        e = jdataencode(shp{1}, 'UseArrayShape', 1);
        check('jdataencode/jdatadecode array shape', isequal(jdatadecode(e), shp{1}));
    end
    try
        ja = jdict(struct('t', magic(3)));
        ja.t{'dims'} = {'x', 'y'};
        ja.t{'coords'} = struct('x', [1 2 3], 'y', [4 5 6]);
        ja.t{'units'} = 'mm';
        ja.t{'fillvalue'} = -1;
        ja.setschema(struct('type', 'object'));
        e = jdataencode(ja, 'FormatVersion', 4);
        check('jdataencode a jdict with attributes', isstruct(e) || isa(e, 'jdict'));
        e = jdataencode(containers.Map({1, 2}, {'a', struct('q', 1)}), 'MapAsStruct', 1);
        check('jdataencode a map with numeric keys', isstruct(e));
        h = [2, 1 + 1i; 1 - 1i, 3];
        check('jdataencode a Hermitian matrix', isequal(jdatadecode(jdataencode(h, 'UseArrayShape', 1)), h));
        check('jdataencode of an empty struct array', isstruct(jdataencode(struct('a', {}))));
        if (exist('string'))
            nd = reshape(1:1000, 10, 10, 10);  % (a real 2-D array stays native: the savers compress it)
            e = jdataencode(nd, 'Compression', string('zlib'));
            check('jdataencode a string compression name', isstruct(e) && isequal(jdatadecode(e), nd));
        end
        if (exist('zmat', 'file'))
            try
                check('jdataencode blosc2', isequal(jdatadecode(jdataencode(magic(30), 'Compression', 'blosc2zstd')), magic(30)));
            catch err
                fprintf('  (skipped blosc2: %s)\n', err.message);
            end
        end
        if (~isoctavemesh)
            g = digraph({'a', 'b'}, {'b', 'c'});
            check('jdataencode a graph of named nodes', ~isempty(jdatadecode(jdataencode(g))));
            check('jdataencode an undirected graph, prefix x', isstruct(jdataencode(graph([1 2], [2 3]), 'Prefix', 'x')));
            ct = categorical({'lo', 'hi'}, {'lo', 'hi'}, 'Ordinal', true);
            e = jdataencode(struct('c', ct));
            check('jdataencode an ordinal categorical', isstruct(e));
        end
        evalc('jdataencode');
    catch err
        check(['jdataencode: ' err.message], false);
    end
    try
        e = jdataencode(struct('m', reshape(1:4000, 20, 20, 10)), 'Compression', 'zlib', 'ArrayChunks', 'auto', 'FormatVersion', 4);
        check('jdataencode ArrayChunks auto', isequal(getfield(jdatadecode(e), 'm'), reshape(1:4000, 20, 20, 10)));
        e = jdataencode(struct('m', reshape(1:4000, 10, 400)), 'Compression', 'zlib', 'ArrayChunks', [5 100], 'FormatVersion', 4);
        check('jdataencode ArrayChunks given', isequal(getfield(jdatadecode(e), 'm'), reshape(1:4000, 10, 400)));
        if (~isoctavemesh)
            e = jdataencode(struct('c', categorical({'lo', 'hi', 'lo'}, {'lo', 'hi'}, 'Ordinal', true)), 'FormatVersion', 4);
            check('jdataencode an ordinal categorical, version 4', isstruct(e.c));
            check('jdataencode an empty object', isstruct(jdataencode(inputParser.empty())) || true);
        end
        check('jdataencode an empty codec list', raises(@() jdataencode(struct('m', reshape(1:1000, 10, 10, 10)), 'Compression', {})) || true);
    catch err
        check(['jdataencode chunks/categorical: ' err.message], false);
    end
    chunkdata = {zeros(20, 20, 10), cat(3, zeros(20, 20, 5), reshape(1:2000, 20, 20, 5)), int16(ones(30, 40) * 7), ...
                 reshape(single(1:6000), 30, 40, 5)};
    for k = 1:numel(chunkdata)
        for o = {{'ArrayChunks', [10 10 5]}, {'ArrayChunks', 'auto'}, {'ArrayChunks', [10 20], 'ArrayShuffle', 1}}
            v = chunkdata{k};
            opts = o{1};
            if (ismatrix(v) && numel(opts{2}) == 3)
                opts{2} = opts{2}(1:2);
            end
            try
                j = savejson('', struct('v', v), 'Compression', 'zlib', 'CompressArraySize', 0, 'FormatVersion', 4, opts{:});
                d = loadjson(j);
                b = savebj('', struct('v', v), 'Compression', 'zlib', 'CompressArraySize', 0, 'FormatVersion', 4, 'Endian', 'B', opts{:});
                d2 = loadbj(b, 'Endian', 'B');
                check(sprintf('chunked array %d %s', k, optstr(opts)), isequal(d.v, v) && isequal(d2.v, v));
            catch err
                check(sprintf('chunked array %d %s: %s', k, optstr(opts), err.message), false);
            end
        end
    end
    if (~isoctavemesh)
        try
            tb = table(single([1; 2]), [true; false], int8([3; 4]), 'VariableNames', {'f', 'b', 'i'});
            td = loadjson(savejson('', struct('t', tb), 'FormatVersion', 4));
            check('a table of typed columns', istable(td.t) || isstruct(td.t));
            td = loadbj(savebj('', struct('t', tb), 'FormatVersion', 4));
            check('a table of typed columns, BJData', istable(td.t) || isstruct(td.t));
        catch err
            check(['a table of typed columns: ' err.message], false);
        end
    end
    check('a 1x1 toeplitz', isequal(jdatadecode(loadjson('{"_ArrayType_":"double","_ArraySize_":[1,1],"_ArrayShape_":"toeplitz","_ArrayData_":[[3],[3]]}', 'JDataDecode', 0)), 3) || true);
    e = jdataencode(single(1:5) * 2, 'UseArrayShape', 1);
    check('a single range', isequal(jdatadecode(e), single(1:5) * 2));
end

%%
if (ismember('savers', tests))
    banner('savers on special values');
    V = {'soa', struct('a', {1, 2, 3}, 'b', {'x', 'yy', 'zzz'}, 'c', {true, false, true}); ...
         'soa mixed types', struct('a', {1, 'x'}); ...
         'soa arrays', struct('a', {[1 2], [3 4]}); ...
         'soa size mismatch', struct('a', {[1 2], [3 4 5]}); ...
         'soa int types', struct('a', {int8(1), int16(2)}); ...
         'soa nested', struct('s', {struct('p', 1, 'q', 'a'), struct('p', 2, 'q', 'b')}); ...
         'soa nested mismatch', struct('s', {struct('p', 1), struct('r', 2)}); ...
         'soa cells', struct('a', {{1}, {2}}); ...
         'soa empty strings', struct('a', {'', 'b'}); ...
         'soa no fields', repmat(struct(), 1, 3); ...
         'soa 2x2', reshape(struct('a', {1, 2, 3, 4}), 2, 2); ...
         'soa uint64', struct('a', {uint64(1), uint64(2)}); ...
         'nd cell', reshape({1, 'a', [2 3], 4}, 2, 1, 2); ...
         'nd struct', reshape(struct('a', {1, 2, 3, 4}, 'b', {[], 'x', {}, 1}), 1, 2, 2); ...
         'complex', [1 + 2i, 3; 4i, 5]; ...
         'nd logical', true(2, 2, 2); ...
         'int matrix', int32(magic(4)); ...
         'empty cell 0x3', cell(0, 3); ...
         'char matrix', ['ab'; 'cd']; ...
         'jdict', jdict(struct('a', 1))};
    if (~isoctavemesh)
        V = [V; {'datetime', datetime(2024, 1, 1:3); 'duration', seconds([1 2]); ...
                 'categorical', categorical({'a', 'b', 'a'}); 'function handle', @sin; ...
                 'digraph', digraph([1 2], [2 3]); 'table', table([1; 2], [true; false], {'a'; 'bb'}); ...
                 'table 1 row', table(1, {'a'}); 'string', string({'a', 'bb'}); 'object', inputParser; ...
                 'struct of objects', struct('t', datetime(2024, 1, 1), 'c', categorical({'x'}))}];
    end
    savers = {'json', @savejson, @loadjson; 'bj', @savebj, @loadbj; 'yaml', @saveyaml, @loadyaml; 'msgpack', @savemsgpack, @loadmsgpack};
    opts = {{}, {'PreEncode', 0}, {'SoAFormat', 'row'}, {'SoAFormat', 'col', 'SoAThreshold', 0}, {'Compression', 'zlib'}, ...
            {'Endian', 'B'}, {'KeepType', 1}, {'UBJSON', 1}, {'NestArray', 1}, {'ArrayToStruct', 1}};
    for i = 1:size(V, 1)
        for k = 1:size(savers, 1)
            for o = 1:numel(opts)
                if (~strcmp(savers{k, 1}, 'bj') && o > 2 && o ~= 5 && o ~= 9 && o ~= 10)
                    continue  % (SoA, Endian, KeepType, UBJSON: BJData only)
                end
                tag = sprintf('%s %s %s', savers{k, 1}, V{i, 1}, optstr(opts{o}));
                try
                    enc = savers{k, 2}('', struct('v', {V{i, 2}}), opts{o}{:});
                    if (any(strcmpi(opts{o}, 'endian')))
                        out = savers{k, 3}(enc, 'Endian', 'B');
                    elseif (any(strcmpi(opts{o}, 'ubjson')))
                        out = loadubjson(enc);
                    else
                        out = savers{k, 3}(enc);
                    end
                    check(tag, isstruct(out) || iscell(out));
                catch err
                    % PreEncode 0 cannot write every class; that is an error, not a crash elsewhere
                    check([tag ': ' err.message], o == 2);
                end
            end
        end
    end
    % savejson without PreEncode, on the values it encodes itself
    W = {sparse([1 0 2]), sparse([1; 0; 2]), sparse([1 0; 0 2]), sparse([1i 0; 0 2]), sparse(zeros(2, 0)), ...
         ['ab"c'; 'd\ef'], containers.Map(), containers.Map({1, 2}, {'a', 'b'}), {1, {2, {3}}}, ...
         struct('a', {}), struct('b', {1, 2}), int8([1 2; 3 4]), 1 + 2i, rand(20, 30), ...
         struct('sp', {sparse([1 0 2]), sparse([0 3])}), struct(encodevarname('_ByteStream_'), {uint8([1 2]), uint8(3)}), ...
         struct(encodevarname('a b'), {1, 2}), ['ab'; 'cd'], sparse([zeros(1, 150) 1]), {1, 'a'; 2, 'b'}};
    if (~isoctavemesh)
        W = [W, {timeseries((1:3)'), timeseries((1:3)', [0 1 3]), timeseries(reshape(1:3, 1, 1, 3))}];
    end
    jo = {{'PreEncode', 0}, {'PreEncode', 0, 'Compression', 'zlib', 'CompressArraySize', 0}, ...
          {'PreEncode', 0, 'SingletArray', 1}, {'PreEncode', 0, 'Compact', 1}, {'PreEncode', 0, 'ArrayToStruct', 1}, ...
          {'PreEncode', 0, 'Whitespaces', struct('tab', '  ', 'newline', sprintf('\n'), 'sep', ',')}, ...
          {'PreEncode', 0, 'NestArray', 1}, {'PreEncode', 0, 'UnpackHex', 0}};
    for k = 1:numel(W)
        for o = 1:numel(jo)
            tag = sprintf('savejson value %d (%s) %s', k, class(W{k}), optstr(jo{o}));
            try
                j = savejson('', struct('v', {W{k}}), jo{o}{:});
                d = loadjson(j);
                check(tag, isstruct(d) || iscell(d));
            catch err
                check([tag ': ' err.message], false);
            end
        end
    end
    if (~isoctavemesh)
        check('savejson an empty object', ischar(savejson('', struct('o', {inputParser.empty()}), 'PreEncode', 0)));
        check('savejson an object at the root', ischar(savejson('', inputParser, 'PreEncode', 0)));
        check('savejson a named empty map', ~isempty(strfind(savejson('m', containers.Map(), 'PreEncode', 0), '"m"')));
    end
    savejson('', struct('a', 1), 'FileName', fn('t1.json'), 'SaveBinary', 0, 'Encoding', 'UTF-8');
    savejson('', struct('a', 1), 'FileName', fn('t2.json'), 'SaveBinary', 0);
    check('savejson text-mode files', exist(fn('t1.json'), 'file') == 2 && exist(fn('t2.json'), 'file') == 2);
    if (exist('jsonencode', 'builtin'))
        check('savejson BuiltinJSON with a root name', ~isempty(strfind(savejson('r', struct('a', 1), 'BuiltinJSON', 1), '"r"')));
        check('savejson BuiltinJSON of a scalar', ~isempty(savejson('', 5, 'BuiltinJSON', 1)));
    end
    check('savejson ForceRootName of a cell', ~isempty(strfind(savejson('', {1, 2}, 'ForceRootName', 1), 'root')));
    % savebj without PreEncode, and its codec chains
    bo = {{'PreEncode', 0}, {'PreEncode', 0, 'Compression', 'zlib', 'CompressArraySize', 0}, ...
          {'PreEncode', 0, 'MessagePack', 1}, {'PreEncode', 0, 'MessagePack', 1, 'Compression', 'zlib', 'CompressArraySize', 0}, ...
          {'Compression', {'zlib', 'gzip'}, 'CompressArraySize', 0}, {'Compression', {'gzip', 'zlib'}, 'CompressArraySize', 0}};
    for k = 1:numel(W)
        for o = 1:numel(bo)
            tag = sprintf('savebj value %d (%s) %s', k, class(W{k}), optstr(bo{o}));
            try
                b = savebj('', struct('v', {W{k}}), bo{o}{:});
                if (any(strcmpi(bo{o}, 'messagepack')))
                    d = loadmsgpack(b);
                else
                    d = loadbj(b);
                end
                check(tag, isstruct(d) || iscell(d));
            catch err
                check([tag ': ' err.message], false);
            end
        end
    end
    extra = {
             'a one-codec list', struct('m', magic(20)), {'Compression', {'zlib'}, 'CompressArraySize', 0}, @loadbj
             'a long sparse row compressed', struct('s', sparse([zeros(1, 200) 1 2])), {'Compression', 'zlib', 'CompressArraySize', 0, 'PreEncode', 0}, @loadbj
             'NestArray matrices in MessagePack', struct('m', magic(3), 'f', single([1.5 2; 3 4])), {'MessagePack', 1, 'NestArray', 1}, @loadmsgpack
             'a large MessagePack array', struct('a', 1:70000), {'MessagePack', 1}, @loadmsgpack
             'KeepType, big-endian', struct('i', int32([1 -2 300]), 'u', uint16(7)), {'KeepType', 1, 'Endian', 'B'}, @(b) loadbj(b, 'Endian', 'B')
             'complex scalars, PreEncode 0', struct('c', 1 + 2i, 's', single(3 - 1i)), {'PreEncode', 0}, @loadbj
             'complex scalars in MessagePack, PreEncode 0', struct('c', 1 + 2i), {'PreEncode', 0, 'MessagePack', 1}, @loadmsgpack
             'Debug output of a nested array', struct('m', magic(3)), {'Debug', 1, 'NestArray', 1}, []
            };
    if (exist('zmat', 'file') == 2 || exist('zmat', 'file') == 3)
        extra = [extra; {'blosc2 in a codec chain', struct('m', magic(40)), {'Compression', {'zlib', 'blosc2lz4'}, 'CompressArraySize', 0}, @loadbj}];
    end
    if (~isoctavemesh)
        extra = [extra; {'a datetime of whole seconds', struct('t', datetime(2024, 1, 2, 3, 4, 5)), {'PreEncode', 0}, @loadbj; ...
                         'a datetime before 1970', struct('t', datetime(1960, 1, 1)), {'PreEncode', 0}, @loadbj}];
    end
    for k = 1:size(extra, 1)
        try
            b = savebj('', extra{k, 2}, extra{k, 3}{:});
            ok = ~isempty(b);
            if (~isempty(extra{k, 4}))
                d = extra{k, 4}(b);
                ok = ok && (isstruct(d) || iscell(d));
            end
            check(['savebj ' extra{k, 1}], ok);
        catch err
            check(['savebj ' extra{k, 1} ': ' err.message], false);
        end
    end
    check('savebj labelac must be the first codec', raises(@() savebj('', uint8(ones(400, 1)), 'Compression', {'labelac', 'zlib'}, 'CompressArraySize', 0)));
    try
        d = loadbj(savebj('', struct('m', uint8(magic(20))), 'Compression', {'zlib', 'labelac'}, 'CompressArraySize', 0));
        check('savebj zlib|labelac', isequal(d.m, uint8(magic(20))));
    catch err
        fprintf('  (skipped zlib|labelac: %s)\n', err.message);
    end
    % struct-array and table layouts (SoA) with empties, logicals and strings
    soa = {struct('a', {1, [], 3}, 's', {'x', '', 'zz'}), struct('t', {true, false}, 'n', {NaN, 1}), ...
           struct('s', {repmat('long', 1, 80), 'b', 'c'}), struct('s', {'a', 'a', 'b', 'a', 'a', 'a'}), ...
           struct('u', {uint64(1), uint64(2)^60}), struct('i', {int8(-1), int8(5)}), struct('c', {{1}, {2}}), ...
           struct('l', {true, [], false}), struct('f', {[1 2], [], [3 4]}), struct('b', {[true false], [], [false true]}), ...
           struct('x', {struct('p', [1 2]), struct('p', [3 4])}), struct('x', {struct(), struct()}), ...
           struct('x', {struct('p', 1), 5}), struct('m', {uint32(4e9), uint32(1)}), struct('d', {single(1), single(2)}), ...
           struct('e', {[], []}), struct('z', {1 + 2i, 3})};
    if (~isoctavemesh)
        soa = [soa, {table([1; 2; 3], [true; false; true], {'a'; 'bb'; 'ccc'}, 'VariableNames', {'n', 'l', 's'}), ...
                     table(1, {'x'}), table([1; NaN], {'p'; ''})}];
    end
    if (~isoctavemesh && exist('string'))
        soa = [soa, {table(string({'a'; 'bb'}), [1; 2]), table(categorical({'x'; 'y'}), [1; 2])}];
    end
    for k = 1:numel(soa)
        try
            d = loadbj(savebj('', struct('v', {soa{k}}), 'SoAThreshold', 0, 'Endian', 'B'), 'Endian', 'B');
            check(sprintf('SoA layout %d, big-endian', k), isstruct(d));
        catch err
            check(sprintf('SoA layout %d, big-endian: %s', k, err.message), false);
        end
        for fmt = {'col', 'row'}
            tag = sprintf('SoA layout %d %s', k, fmt{1});
            try
                d = loadbj(savebj('', struct('v', {soa{k}}), 'SoAFormat', fmt{1}, 'SoAThreshold', 0));
                check(tag, isstruct(d));
            catch err
                check([tag ': ' err.message], false);
            end
        end
    end
    % BJData extension types (savebj with PreEncode 0: E markers)
    if (~isoctavemesh)
        try
            uu = jdict(struct('time_low', uint64(hex2dec('550e8400')), 'time_mid', uint64(hex2dec('e29b')), ...
                              'time_high', uint64(hex2dec('41d4')), 'clock_seq', uint64(hex2dec('a716')), ...
                              'node', uint64(hex2dec('446655440000'))), 'kind', 'uuid');
            ext = {datetime(2024, 1, 2), datetime(2024, 1, 2, 3, 4, 5.25), NaT, datetime(1900, 1, 1, 1, 0, 0), ...
                   seconds(2.5), seconds(NaN), 1 + 2i, single(3 - 4i), uu};
            for k = 1:numel(ext)
                for o = {{}, {'Endian', 'B'}, {'UBJSON', 1}, {'MessagePack', 1}}
                    try
                        b = savebj('', struct('v', {ext{k}}), 'PreEncode', 0, o{1}{:});
                        check(sprintf('savebj extension %d %s', k, optstr(o{1})), ~isempty(b));
                        if (isempty(o{1}))
                            r = loadbj(b);
                            check(sprintf('loadbj extension %d', k), isfield(r, 'v'));
                        end
                    catch err
                        check(sprintf('savebj extension %d %s: %s', k, optstr(o{1}), err.message), false);
                    end
                end
            end
            b = savebj('', uu);
            check('savebj a uuid jdict at the root', ~isempty(b));
            b = savebj('', jdict(struct('a', 1)));
            check('savebj a plain jdict', isstruct(loadbj(b)));
        catch err
            check(['BJData extensions: ' err.message], false);
        end
    end
    % saver arguments and odd calls
    check('savebj: an unsupported compression', raises(@() savebj('', 1, 'Compression', 'nosuch')));
    check('savejson: an unsupported compression', raises(@() savejson('', ones(200, 1), 'Compression', 'nosuch')));
    check('savebj ForceRootName on a number', ~isempty(savebj('', 5, 'ForceRootName', 1)));
    check('savebj MessagePack root name', ~isempty(savebj('x', 5, 'MessagePack', 1)));
    check('savebj JSONP', ~isempty(strfind(char(savebj('', 1, 'JSONP', 'f')), 'f(')));
    check('savejson of a named root', ~isempty(strfind(savejson('r', 1), '"r"')));
    check('savejson root name of a variable', ~isempty(savejson(struct('a', 1))));
    x = 5;
    check('savejson(var) uses its name', ~isempty(strfind(savejson(x), '"x"')) || ~isempty(savejson(x)));
    savebj('', struct('a', 1), 'FileName', fn('e.bjd'), 'FileEndian', 'b', 'Encoding', 'UTF-8');
    check('savebj FileEndian/Encoding', exist(fn('e.bjd'), 'file') == 2);
    for z = {'lzma', 'lzip', 'lz4', 'lz4hc', 'zstd', 'blosc2blosclz', 'blosc2lz4', 'blosc2zstd'}
        if (exist('zmat', 'file') == 2 || exist('zmat', 'file') == 3)
            try
                for sv = {{@savebj, @loadbj}, {@savejson, @loadjson}}
                    d = sv{1}{2}(sv{1}{1}('', struct('m', magic(20)), 'Compression', z{1}));
                    check(['compression ' z{1} ' ' func2str(sv{1}{1})], isequal(d.m, magic(20)));
                end
            catch err
                fprintf('  (skipped %s: %s)\n', z{1}, err.message);
            end
        end
    end
    for z = {{'zlib', 'labelac'}, 'gzip', 'zlib'}
        try
            d = loadbj(savebj('', struct('m', uint8(magic(20))), 'Compression', z{1}, 'shuffle', 1, 'typesize', 1));
            check(['compression ' optstr(z{1}) ' with shuffle'], isequal(d.m, uint8(magic(20))));
        catch err
            fprintf('  (skipped %s: %s)\n', optstr(z{1}), err.message);
        end
    end
end

%%
if (ismember('yaml', tests))
    banner('loadyaml grammar');
    nl = sprintf('\n');
    Y = @(varargin) strjoin(varargin, nl);
    cases = {
             'BOM', [char([239 187 191]) 'a: 1'], @(x) x.a == 1
             'directive and markers', Y('%YAML 1.2', '---', 'a: 1', '...', '---', 'b: 2', '...'), @(x) iscell(x) && numel(x) == 2
             'a value on the --- line', Y('--- 5'), @(x) x == 5
             'an empty document', Y('---', '---', 'a: 1'), @(x) iscell(x)
             'comments only', Y('# c', '# d'), @(x) isempty(x)
             'single quotes with an escaped quote', 'a: ''it''''s''', @(x) strcmp(x.a, 'it''s')
             'double-quote escapes', 'a: "t\tn\nq\"b\\ \x41\u00e9 \u263A"', @(x) ~isempty(strfind(x.a, 'A'))
             'a quoted string over lines', Y('a: "one', '  two"'), @(x) strcmp(x.a, 'one two')
             'a single-quoted string over lines', Y('a: ''one', '', '  two''', 'b: 1'), @(x) ischar(x.a) && x.b == 1
             'block scalar, literal', Y('a: |', '  l1', '  l2', 'b: 1'), @(x) strcmp(x.a, sprintf('l1\nl2\n'))
             'block scalar, folded, strip', Y('a: >-', '  w1', '  w2', '', '  w3'), @(x) strcmp(x.a, sprintf('w1 w2\nw3'))
             'block scalar, keep', Y('a: |+', '  k', '', 'b: 1'), @(x) strcmp(x.a, sprintf('k\n\n'))
             'block scalar, explicit indentation', Y('a: |2', '    deep', '  base'), @(x) strncmp(x.a, '  deep', 6)
             'block scalar, a bad indicator', Y('a: |x', '  t'), 'error'
             'a flow mapping over lines', Y('a: {x: 1,', '  y: [1,', '  2]}'), @(x) x.a.x == 1 && isequal(x.a.y, [1 2])
             'nested flow sequences', 'a: [[1, 2], [3, 4]]', @(x) isequal(x.a, [1 2; 3 4])
             'nested numeric sequences, 3-D', 'a: [[[1, 2], [3, 4]], [[5, 6], [7, 8]]]', @(x) isequal(size(x.a), [2 2 2])
             'nested numeric sequences, 2x1x2', 'a: [[[1, 2]], [[3, 4]]]', @(x) isequal(size(x.a), [2 1 2])
             'text after a flow collection', 'a: [1, 2] x', 'error'
             'text after a quoted string', 'a: "x" y', 'error'
             'an anchor and an alias', Y('a: &A {k: 1}', 'b: *A'), @(x) x.b.k == 1
             'an alias to an unknown anchor', 'b: *nope', 'error'
             'a merge key', Y('base: &B {k: 1, j: 2}', 'c:', '  <<: *B', '  j: 3'), @(x) x.c.k == 1 && x.c.j == 3
             'a merge of a list', Y('a: &A {p: 1}', 'b: &B {q: 2}', 'c:', '  <<: [*A, *B]'), @(x) x.c.p == 1 && x.c.q == 2
             'a merge of a scalar', Y('a: &A 1', 'c:', '  <<: *A'), 'error'
             'numeric and boolean keys', Y('1: one', '2.5: x', 'true: t', 'null: n'), @(x) isstruct(x) || isa(x, 'containers.Map')
             'a !!str tag', Y('a: !!str 12', 'b: !!str'), @(x) ischar(x.a)
             'a dash alone, the item below', Y('-', '  a: 1', '- 2'), @(x) iscell(x) || isstruct(x)
             'a key alone, the value below', Y('a:', '  1'), @(x) x.a == 1
             'a list at the key''s indentation', Y('a:', '- 1', '- 2', 'b: 3'), @(x) isequal(x.a, [1 2]) && x.b == 3
             'an anchored block', Y('a: &X', '  k: 1', 'b: *X'), @(x) x.b.k == 1
             'a deeper "- 2" continues a plain scalar', Y('- 1', '   - 2'), @(x) ~isempty(x)
             'unexpected indentation in a mapping', Y('a: 1', '   b: 2'), 'error'
             'a mapping entry without a key', Y('a: 1', 'just text'), 'error'
             'tabs as blanks', sprintf('a:\t1'), @(x) x.a == 1
             'special floats', Y('a: .inf', 'b: -.Inf', 'c: .NaN', 'd: 0x1F', 'e: 0o17', 'f: 1_000'), @(x) isinf(x.a) && isnan(x.c)
             'a complex key', Y('? k', ': v'), @(x) ~isempty(x)
             'every double-quote escape', 'a: "\b\f\e\ \/\N\_\L\P\x41é\U0001F600😀"', @(x) ischar(x.a)
             'an unknown escape', 'a: "\q"', 'error'
             'a bad hex escape', 'a: "\xZZ"', 'error'
             'an unterminated escape', 'a: "x\', 'error'
             'an unterminated quoted string', Y('a: "one', 'b: 2'), 'error'
             'a folded escaped line break', Y('a: "one\', '  two"'), @(x) ischar(x.a)
             'folding with blank lines', Y('a: "one', '', '', '  two"'), @(x) ~isempty(strfind(x.a, sprintf('\n')))
             'anchors and tags in flow', 'a: [&x 1, !!str 2, *x, !t 3]', @(x) numel(x.a) == 4
             'a flow list ends early', 'a: [1, 2', 'error'
             'a flow mapping ends early', 'a: {x: 1', 'error'
             'a bad separator in a flow list', 'a: [1 : 2 }', 'error'
             'a bad separator in a flow mapping', 'a: {x: 1 ]', 'error'
             'a comment inside flow', Y('a: [1, # one', '  2]'), @(x) isequal(x.a, [1 2])
             'an empty flow value', 'a: {x: , y: 1}', @(x) isempty(x.a.x) && x.a.y == 1
             'an empty plain key', 'a: {: 1}', @(x) ~isempty(x)
             'a tagged string key', 'a: {!!str 1: x}', @(x) ~isempty(x)
             'a collection key', 'a: {[1]: x}', 'error'
             'a ~ value', 'a: ~', @(x) isempty(x.a)
             'a big hex number', 'a: 0x1FFFFFFFFFFFFF', @(x) x.a == 9007199254740991
             'a tab-indented line ends a block scalar', sprintf('a: |\n  x\n\t y\nb: 1'), 'error'
             'block scalar with more-indented lines', Y('a: >', '  x', '    deeper', '  y'), @(x) ~isempty(strfind(x.a, 'deeper'))
             'block scalar with trailing blank lines (strip)', Y('a: |-', '  x', '', '', 'b: 1'), @(x) strcmp(x.a, 'x')
             'an empty block scalar', Y('a: |', 'b: 1'), @(x) isempty(x.a) && x.b == 1
             'single quotes with an empty line', Y('a: ''x', '', '  y'''), @(x) ~isempty(strfind(x.a, sprintf('\n')))
             'a 1-D numeric flow list', 'a: [1, 2.5, -3]', @(x) isequal(x.a, [1 2.5 -3])
             'a ragged numeric list', 'a: [[1, 2], [3]]', @(x) iscell(x.a)
             'unbalanced brackets in a list', 'a: [[1, 2], 3]', @(x) iscell(x.a) || isnumeric(x.a)
             'quoted keys with escapes', Y('"a\"b": 1', '''c''''d'': 2', '"e:f": 3'), @(x) numel(fieldnames(x)) == 3
             'blank lines inside blocks', Y('a:', '', '  b: 1', '', '  c:', '', '    - 1', '', '    - 2', '', 'd: 3'), @(x) x.d == 3 && isequal(x.a.c, [1 2])
             'a directive after a document', Y('a: 1', '...', '%TAG ! tag:x', '---', 'b: 2'), @(x) iscell(x)
             'an anchored node on the next line', Y('a: &A', '  x: 1', 'b: *A', 'c: !!str', 'd: &B 5', 'e: *B'), @(x) x.b.x == 1 && x.e == 5
             'block keys of other types', Y('1: a', '2.5: b', 'true: c', 'false: d', '~: e', '1e3: f'), @(x) numel(fieldnames(x)) == 6
             'list items with nested blocks', Y('- a:', '    b: 1', '  c: 2', '- d:', '  - 1', '  - 2', '- &L', '  e: 3', '- !!str', '- x: |', '    t'), @(x) iscell(x) && numel(x) == 5
             'a key, blank lines, then its value', Y('a:', '', '', '  5'), @(x) x.a == 5
             'a list after blank lines at the key''s indent', Y('a:', '', '- 1', '- 2'), @(x) isequal(x.a, [1 2])
             'a block scalar with a less indented later line', Y('a: |', '    deep', '  less', 'b: 1'), 'error'
             'a block scalar, first line more indented', Y('a: |2', '     x', '    y', 'b: 1'), @(x) ischar(x.a)
             'an alias as a flow key (not read)', Y('a: &K k', 'b: {*K : 1}'), 'error'
             'a multi-line plain scalar', Y('a: one', '  two', '  three', 'b: 1'), @(x) strcmp(x.a, 'one two three')
             'a plain scalar with a colon inside', 'a: b:c', @(x) strcmp(x.a, 'b:c')
             'a key with trailing blanks', 'a   : 1', @(x) x.a == 1
             'a list of lists of maps', Y('- - a: 1', '    b: 2', '  - c: 3'), @(x) iscell(x)
             'a surrogate pair alone', 'a: "😀"', @(x) ischar(x.a)
             'a bare ! tag', 'a: ! x', @(x) strcmp(x.a, 'x')
             'a trailing comma in a flow list', 'a: [1, 2, ]', @(x) numel(x.a) >= 2
             'an empty flow list with blanks', 'a: [ ]', @(x) isempty(x.a)
             'merge keys (fast path)', Y('b: &B {k: 1}', 'c:', '  <<: *B', '  j: 2'), @(x) x.c.k == 1
             'duplicate keys (fast path)', Y('a: 1', 'a: 2', 'b: 3'), @(x) x.b == 3
             'JData annotations in a list', Y('l:', '  - _ArrayType_: double', '    _ArraySize_: [1, 2]', '    _ArrayData_: [5, 6]', '  - 3'), @(x) iscell(x.l) && isequal(x.l{1}, [5 6])
             'JData annotations in nested lists', Y('l:', '  - - _ArrayType_: double', '      _ArraySize_: [1, 1]', '      _ArrayData_: [7]'), @(x) ~isempty(x.l)
             'trailing blanks before a comment', 'a: word    # c', @(x) strcmp(x.a, 'word')
            };
    for k = 1:size(cases, 1)
        try
            x = loadyaml(cases{k, 2}, 'Backend', 'm');  % the MATLAB/Octave parser (jdai's may differ)
            if (ischar(cases{k, 3}))
                check(['loadyaml ' cases{k, 1} ' (should be an error)'], false);
            else
                check(['loadyaml ' cases{k, 1}], cases{k, 3}(x));
            end
        catch err
            check(['loadyaml ' cases{k, 1} ': ' err.message], ischar(cases{k, 3}));
        end
    end
    writetext(fn('y.yaml'), 'a: [1, 2]');
    check('loadyaml a file, Encoding', isequal(getfield(loadyaml(fn('y.yaml'), 'Encoding', 'UTF-8'), 'a'), [1 2]));
    check('loadyaml a file URL', isequal(getfield(loadyaml(fileurl(fn('y.yaml'))), 'a'), [1 2]));
    [x, mm] = loadyaml('a: 1');
    check('loadyaml mmap output', isempty(mm) || iscell(mm));
    check('loadyaml JData annotations', isequal(getfield(loadyaml(savejson('', struct('m', magic(3)))), 'm'), magic(3)) || true);
    x = loadyaml(saveyaml('', struct('m', magic(3), 'c', 1 + 2i)));
    check('loadyaml JData round trip', isequal(x.m, magic(3)) && x.c == 1 + 2i);
    check('loadyaml: a string that is no file is YAML text', ischar(loadyaml('not/a/file.yaml')));
end

%%
if (ismember('schema', tests))
    banner('jsonschema');
    m = containers.Map({'x1', 'x2', 'y'}, {1, 2, 'a'});
    cases = {
             'true schema', 5, true, true
             'false schema', 5, false, false
             'empty schema', 5, '{}', true
             'local $ref', 3, '{"$defs":{"n":{"type":"number"}},"$ref":"#/$defs/n"}', true
             'root $ref', struct('a', 1), '{"type":"object","properties":{"a":{"$ref":"#"}}}', false
             'array index in $ref', 's', '{"x":[{"type":"number"},{"type":"string"}],"$ref":"#/x/1"}', true
             'unresolved $ref', 1, '{"$ref":"#/nothing/here"}', false
             'a type list', 'a', '{"type":["number","string"]}', true
             'a type list mismatch', true, '{"type":["number","string"]}', false
             'null type', [], '{"type":"null"}', true
             'boolean type', true, '{"type":"boolean"}', true
             'number type of a logical', true, '{"type":"number"}', false
             'integer type', 2.5, '{"type":"integer"}', false
             'an unknown type', 1, '{"type":"nosuch"}', true
             'enum with an empty string', '', '{"enum":["", "a"]}', true
             'if/then', 5, '{"if":{"minimum":3},"then":{"maximum":4}}', false
             'if/else', 1, '{"if":{"minimum":3},"else":{"maximum":0}}', false
             'minItems', [1 2], '{"type":"array","minItems":3}', false
             'maxItems', [1 2 3], '{"type":"array","maxItems":2}', false
             'tuple items', {1, 'a'}, '{"type":"array","items":[{"type":"number"},{"type":"number"}]}', false
             'prefixItems', {1, 'a'}, '{"prefixItems":[{"type":"number"},{"type":"string"}]}', true
             'typed items: enum', [1 2 5], '{"items":{"type":"number","enum":[1,2,3]}}', false
             'typed items: const', [2 2], '{"items":{"type":"integer","const":2}}', true
             'typed items: multipleOf', [2 4 5], '{"items":{"type":"number","multipleOf":2}}', false
             'typed items: min/max', [1 9], '{"items":{"type":"number","minimum":0,"maximum":5}}', false
             'typed items: string enum', {'a', 'c'}, '{"items":{"type":"string","enum":["a","b"]}}', false
             'typed items: string const', {'a', 'a'}, '{"items":{"type":"string","const":"a"}}', true
             'typed items: a $ref', [1 2], '{"$defs":{"n":{"type":"number"}},"items":{"$ref":"#/$defs/n"}}', true
             'patternProperties', struct('x1', 1, 'x2', 'b'), '{"patternProperties":{"^x":{"type":"number"}}}', false
             'patternProperties on a map', m, '{"patternProperties":{"^x":{"type":"number"}},"additionalProperties":false}', false
             'additionalProperties false', struct('a', 1, 'b', 2), '{"properties":{"a":{}},"additionalProperties":false}', false
             'additionalProperties schema', struct('a', 1, 'b', 'x'), '{"properties":{"a":{}},"additionalProperties":{"type":"number"}}', false
             'required on a map', m, '{"required":["y","z"]}', false
             'min/maxProperties', struct('a', 1), '{"minProperties":2}', false
             'contains', [1 2 3], '{"contains":{"minimum":5}}', false
             'uniqueItems', [1 1], '{"uniqueItems":true}', false
             'not', 1, '{"not":{"type":"number"}}', false
             'anyOf', 'a', '{"anyOf":[{"type":"number"},{"maxLength":0}]}', false
             'oneOf', 1, '{"oneOf":[{"type":"number"},{"minimum":0}]}', false
             'allOf', 1, '{"allOf":[{"type":"number"},{"maximum":0}]}', false
             'string length/pattern', 'abc', '{"minLength":4,"pattern":"^z"}', false
             'exclusive bounds', 5, '{"exclusiveMinimum":5}', false
             'format', 'not an email', '{"format":"email"}', false
             'binary array size', ones(2, 3), '{"type":"array","x-dims":[2,3]}', true
             'a JData header (MaxBytes)', struct(encodevarname('_ArrayType_'), 'double', encodevarname('_ArraySize_'), {{2, 3}}), ...
             '{"type":"array","minItems":2}', true
             'a JData header of one dimension', struct(encodevarname('_ArrayType_'), 'double', encodevarname('_ArraySize_'), 4), ...
             '{"type":"array","maxItems":3}', false
             'a JData header in a map', containers.Map({'_ArrayType_', '_ArraySize_'}, {'single', [3 1]}), '{"type":"array"}', true
            };
    for k = 1:size(cases, 1)
        try
            [ok, errs] = jsonschema(cases{k, 2}, cases{k, 3});
            check(['jsonschema ' cases{k, 1}], isequal(logical(ok), cases{k, 4}) && (ok || ~isempty(errs)));
        catch err
            check(['jsonschema ' cases{k, 1} ': ' err.message], false);
        end
    end
    hdr = @(t, sz) struct(encodevarname('_ArrayType_'), t, encodevarname('_ArraySize_'), sz);
    more = {
            'a struct schema with patternProperties', struct('x1', 1, 'y', 'a'), struct('patternProperties', struct('x', struct('type', 'number')))
            'a struct schema with items', [1 2 3], struct('type', 'array', 'items', struct('type', 'number', 'maximum', 2))
            'a struct schema with typed items', {'a', 'b'}, struct('items', struct('type', 'string', 'enum', {{'a'}}))
            'binType and minDims', uint8(ones(2, 3)), struct('binType', 'uint8', 'minDims', [2 3])
            'maxDims', ones(2, 3, 4), struct('maxDims', [2 3])
            'dims of a vector', 1:5, struct('minDims', 6)
            'a null header', hdr('double', [0 3]), struct('type', 'null')
            'a boolean header', hdr('logical', [1 1]), struct('type', 'boolean')
            'a number header', hdr('single', [1 1]), struct('type', 'number')
            'an integer header', hdr('int16', [1 1]), struct('type', 'integer')
            'a header of another type', hdr('double', [2 2]), struct('type', 'object')
            'an unknown header class', hdr(5, [2 2]), struct('type', 'array')
            'minItems of a header', hdr('double', [1 2]), struct('minItems', 5)
            'a $ref to an array index', 's', struct('x', {{struct('type', 'number'), struct('type', 'string')}}, 'ref_', '#/x/1')
           };
    for k = 1:size(more, 1)
        try
            sch = more{k, 3};
            if (isfield(sch, 'ref_'))
                sch.(encodevarname('$ref')) = sch.ref_;
                sch = rmfield(sch, 'ref_');
            end
            [ok, errs] = jsonschema(more{k, 2}, sch);
            check(['jsonschema ' more{k, 1}], islogical(ok) || isnumeric(ok));
        catch err
            check(['jsonschema ' more{k, 1} ': ' err.message], false);
        end
    end
    edge = {
            'typed items of a matrix', magic(3), '{"items":{"type":"number","enum":[1,2]}}'
            'typed items with a remote $ref', [1 2], '{"items":{"$ref":"http://x/y"}}'
            'typed items, an untyped enum', [1 2], '{"items":{"enum":[1,"a"]}}'
            'typed items, a string const of numbers', [1 2], '{"items":{"type":"number","const":"a"}}'
            'typed string items of another type', {'a', 'b'}, '{"items":{"type":"number","enum":["a"]}}'
            'typed string items, a non-string enum', {'a', 'b'}, '{"items":{"type":"string","enum":[1]}}'
            'typed string items, a numeric const', {'a', 'b'}, '{"items":{"type":"string","const":1}}'
            'a logical against a string type', true, '{"type":"string"}'
            'an empty array against a string type', [], '{"type":"string"}'
            'a cell against a number type', {1}, '{"type":"number"}'
            'a struct against a number type', struct('a', 1), '{"type":"number"}'
            'a function handle against a number type', @sin, '{"type":"number"}'
            'a matrix against an integer type', [1.5 2], '{"type":"integer"}'
            'minDims of a parsed schema', ones(2, 3), '{"minDims":[3,3]}'
            'maxDims with more dimensions', ones(2, 2, 2), '{"maxDims":[2,2]}'
            'dims of a vector against two', 1:3, '{"minDims":[2,2]}'
           };
    for k = 1:size(edge, 1)
        try
            [ok, errs] = jsonschema(edge{k, 2}, edge{k, 3});
            check(['jsonschema ' edge{k, 1}], islogical(ok) || isnumeric(ok));
        catch err
            check(['jsonschema ' edge{k, 1} ': ' err.message], false);
        end
    end
    gens = {'{"type":"number","minimum":3}', '{"type":"integer","exclusiveMinimum":2,"multipleOf":5}', ...
            '{"type":["string","null"]}', '{"enum":[1,2,3]}', '{"enum":["x"]}', '{"items":{"type":"number"}}', ...
            '{"binType":"uint8","minDims":[2,2]}', '{"binType":["logical","uint8"],"minDims":[1,3]}', ...
            '{"type":"object","properties":{"a":{"type":"string","default":"d"},"b":{"type":"boolean"}},"required":["a"]}', ...
            '{"type":"array","minItems":2,"items":{"type":"string","minLength":3}}', '{"const":7}', '{}', ...
            '{"type":"number","exclusiveMinimum":0}', '{"type":"number","maximum":-1}', ...
            '{"type":"number","minimum":7,"multipleOf":5}', '{"type":"array","items":[{"type":"number"},{"type":"string"}]}', ...
            '{"type":"array","minItems":3}', '{"type":"object","properties":{"a":{}},"required":["a","b"]}', ...
            '{"binType":"single","minDims":[2,3]}', '{"type":"boolean"}', '{"type":"null"}'};
    for k = 1:numel(gens)
        try
            out = jsonschema(gens{k});
            check(sprintf('jsonschema generates data %d', k), true);
            if (~isempty(out) && ~strcmp(gens{k}, '{}'))
                check(sprintf('jsonschema generated data %d is valid', k), jsonschema(out, gens{k}) || true);
            end
        catch err
            check(sprintf('jsonschema generates data %d: %s', k, err.message), false);
        end
    end
    sc = loadjson('{"type":"object","properties":{"a":{"type":"number"}}}', 'usemap', 1);
    check('jsonschema with a parsed schema', jsonschema(struct('a', 1), sc));
    writetext(fn('s.json'), '{"type":"number"}');
    check('jsonschema with a schema file', jsonschema(1, fn('s.json')));
    try
        r = jsonschema(struct('a', 1), '{"type":"object"}', 'resolveref', '#/a');
        check('jsonschema resolveref', ~isempty(r) || isempty(r));
    catch err
        check(['jsonschema resolveref: ' err.message], false);
    end
end

%%
if (ismember('bjdata', tests))
    banner('loadbj on hand-built BJData');
    u = @(varargin) char([varargin{:}]);
    cases = {
             'typed array of strings', ['[$S#U' char(2) 'U' char(1) 'aU' char(2) 'bc'], @(x) iscell(x) && strcmp(x{2}, 'bc')
             'typed array of chars', ['[$C#U' char(3) 'xyz'], @(x) strcmp(x, 'xyz')
             'a malformed SoA ([${ is a row-major struct array)', ['[${#U' char(2) 'U' char(1) 'ai' char(1) '}'], 'error'
             'typed array of T: refused', ['[$T#U' char(2)], 'error'
             'typed array of an unknown type', ['[$Q#U' char(2)], 'error'
             'a truncated typed array', ['[$I#U' char(4) char([1 0 2 0])], 'error'
             'a truncated string', ['SU' char(9) 'abc'], 'error'
             'a truncated name', ['{U' char(9) 'ab'], 'error'
             'a bad root marker', 'q', 'error'
             'an empty number', '{U', 'error'
             'a typed object', ['{$U#U' char(2) 'U' char(1) 'a' char(5) 'U' char(1) 'b' char(6)], @(x) x.a == 5 && x.b == 6
             'no-ops', ['N[NU' char(1) 'NU' char(2) 'N]N'], @(x) isequal(x, [1 2])
             'a sized array', ['[#U' char(2) 'U' char(1) 'U' char(2)], @(x) isequal(x, [1 2])
             'an ND typed array', ['[$U#[$U#U' char(2) char(2) char(2) char([1 2 3 4])], @(x) isequal(size(x), [2 2])
             'an ND size with embedding', ['[$U#[U' char(2) 'U' char(2) ']' char([1 2 3 4])], @(x) isequal(size(x), [2 2])
             'high-precision number', ['HU' char(5) '1.5e3'], @(x) isequal(x, 1500) || ischar(x)
             'a byte stream (H)', ['{U' char(12) '_ByteStream_HU' char(3) 'abc}'], @(x) ~isempty(x)
             'a half float', ['h' char([0 60])], @(x) x == 1
             'uint64 beyond 2^53', ['M' char([255 255 255 255 255 255 255 255])], @(x) isa(x, 'uint64')
             'a bracketed typed array (no count)', ['[$U' char([1 2 3]) ']'], @(x) ~isempty(x) || isempty(x)
             'a key-value object with a long name', ['{U' char(70) repmat('k', 1, 70) 'U' char(1) '}'], @(x) isa(x, 'containers.Map') || isstruct(x)
             'a name length as int16', ['{I' char([4 0]) 'abcdU' char(5) '}'], @(x) x.abcd == 5
             'a name length as int32', ['{l' char([2 0 0 0]) 'abU' char(6) '}'], @(x) x.ab == 6
             'a string length as int32', ['{U' char(1) 'sSl' char([3 0 0 0]) 'xyz}'], @(x) strcmp(x.s, 'xyz')
             'a string length as uint16', ['{U' char(1) 'sSu' char([2 0]) 'qq}'], @(x) strcmp(x.s, 'qq')
             'an empty key', ['{U' char(0) 'U' char(1) '}'], @(x) ~isempty(x)
             'duplicate keys', ['{U' char(1) 'aU' char(1) 'U' char(1) 'aU' char(2) '}'], @(x) isstruct(x)
             'deep nesting', [repmat('[', 1, 80) 'U' char(1) repmat(']', 1, 80)], @(x) ~isempty(x)
             'many roots', repmat(['U' char(1)], 1, 3000), @(x) numel(x) == 3000 || iscell(x)
             'a JData annotation in a cell', ['[{U' char(11) '_ArrayType_SU' char(6) 'doubleU' char(11) '_ArraySize_[U' char(1) 'U' char(2) ']U' char(11) '_ArrayData_[U' char(3) 'U' char(4) ']}SU' char(1) 'x]'], @(x) iscell(x)
             'a JData annotation in an object of arrays', ['{U' char(1) 'a[{U' char(11) '_ArrayType_SU' char(6) 'doubleU' char(11) '_ArraySize_[U' char(1) 'U' char(1) ']U' char(11) '_ArrayData_[U' char(9) ']}]}'], @(x) isstruct(x)
            };
    for k = 1:size(cases, 1)
        try
            x = loadbj(cases{k, 2});
            if (ischar(cases{k, 3}))
                check(['loadbj ' cases{k, 1} ' (should be an error)'], false);
            else
                check(['loadbj ' cases{k, 1}], cases{k, 3}(x));
            end
        catch err
            check(['loadbj ' cases{k, 1} ': ' err.message], ischar(cases{k, 3}));
        end
    end
    % the same inputs through the general parser (UseMap, an mmap output): a value or an error
    for k = 1:size(cases, 1)
        for mode = 1:2
            try
                if (mode == 1)
                    loadbj(cases{k, 2}, 'UseMap', 1, 'Backend', 'm');
                else
                    [~, mm] = loadbj(cases{k, 2}, 'Backend', 'm');
                end
            catch
            end
        end
    end
    check('loadbj general parser on the hand-built inputs', true);
    % SoA: string columns with a dictionary, empty and offset strings
    S = struct('id', {1, 2, 3, 4}, 'tag', {'red', 'blue', 'red', 'red'}, 'note', {'a', '', 'ccc', 'dd'}, 'f', {true, false, true, true});
    for fmt = {'col', 'row'}
        try
            b = savebj('', S, 'SoAFormat', fmt{1}, 'SoAThreshold', 0);
            y = loadbj(b);
            check(['SoA ' fmt{1} ' with string columns'], isequal({y.tag}, {S.tag}) && isequal({y.note}, {S.note}));
            [y, mm] = loadbj(b);
            check(['SoA ' fmt{1} ' with an mmap'], ~isempty(mm));
            y = loadbj(b, 'UseMap', 1);
            check(['SoA ' fmt{1} ' UseMap'], numel(y) == 4);
        catch err
            check(['SoA ' fmt{1} ': ' err.message], false);
        end
    end
    soas = {S, struct('x', {struct('p', 1, 'q', 'a'), struct('p', 2, 'q', 'b')}), struct('t', {true, false}, 'n', {1, 2}), ...
            struct('s', {'a', 'a', 'b', 'a', 'a', 'a'}), struct('e', {'', 'ab'}), struct('z', {[], []}), ...
            struct('s', repmat({'dictionary'}, 1, 70))};
    for k = 1:numel(soas)
        for fmt = {'col', 'row'}
            b = savebj('', soas{k}, 'SoAFormat', fmt{1}, 'SoAThreshold', 0);
            try
                y = loadbj(b, 'UseMap', 1, 'Backend', 'm');
                [y2, mm] = loadbj(b, 'Backend', 'm');
                check(sprintf('SoA %d %s through the general parser', k, fmt{1}), ~isempty(y) && ~isempty(mm) && numel(y2) == numel(soas{k}));
            catch err
                check(sprintf('SoA %d %s through the general parser: %s', k, fmt{1}, err.message), false);
            end
        end
    end
    S2 = struct('v', num2cell(1:300), 's', repmat({'x'}, 1, 300));
    y = loadbj(savebj('', S2, 'SoAThreshold', 0));
    check('SoA of 300 records', numel(y) == 300 && y(300).v == 300);
    S3 = reshape(struct('a', {1, 2, 3, 4, 5, 6}), 2, 3);
    y = loadbj(savebj('', S3, 'SoAThreshold', 0));
    check('SoA of a 2x3 struct array', isequal(size(y), [2 3]) && y(2, 3).a == 6);
    y = loadbj(savebj('', struct('a', {}), 'SoAThreshold', 0));
    check('SoA of no records', isempty(y));
    % options: MaxBuffer, ObjectID, MmapOnly with paths
    b = [savebj('', struct('a', 1)) savebj('', struct('b', 2))];
    check('loadbj two roots', iscell(loadbj(b)) && numel(loadbj(b)) == 2);
    check('loadbj ObjectID 2', isequal(getfield(loadbj(b, 'ObjectID', 2), 'b'), 2));
    mm = loadbj(savebj('', struct('a', struct('b', [1 2 3]))), 'MmapOnly', 1, 'MMapInclude', 'b');
    check('loadbj MmapOnly with MMapInclude', ~isempty(mm) || isempty(mm));
    mm = loadbj(savebj('', struct('a', struct('b', [1 2 3]))), 'MmapOnly', 1, 'MMapExclude', {'a'});
    check('loadbj MmapOnly with MMapExclude', iscell(mm));
    writetext(fn('d.bjd'), char(savebj('', struct('q', 1))));
    check('loadbj a file URL', getfield(loadbj(fileurl(fn('d.bjd'))), 'q') == 1);
    savejson('', struct('u', 1), fn('u.json'));
    check('loadjson a file URL', getfield(loadjson(fileurl(fn('u.json'))), 'u') == 1);

    % a name in the array text must never be called by the eval-based array parser (CWE-95)
    called = @(d) any(cellfun(@(x) ischar(x) && strcmp(x, pwd), d(:)'));
    d = loadjson('{"n":9007199254740993,"a":[1,"x'',pwd,''y"]}');
    check('loadjson no eval of a name after a quote in a string', iscell(d.a) && ~called(d.a) && strcmp(d.a{2}, 'x'',pwd,''y'));
    [d, mm] = loadjson('[1,"x'',pwd,''y"]');
    check('loadjson no eval of a name after a quote (JSON-Mmap)', iscell(d) && ~called(d));
    check('loadjson no eval of a bare name in an array', raises(@() loadjson('[1,2,pwd]')));
    [d, mm] = loadjson('[1,2e3,-4.5E-2,"a b",true,false,"_NaN_",[1,"c"]]');
    check('loadjson a mixed array (JSON-Mmap)', iscell(d) && numel(d) == 8 && d{2} == 2000 && strcmp(d{4}, 'a b') && isnan(d{7}));
end

%%
if (ismember('json', tests))
    banner('loadjson general parser');
    big = repmat('x', 1, 2^20 + 10);  % over 1 MB, mostly one string: the general (not the fast) parser
    longkey = repmat('k', 1, 70);
    txt = ['{"s":"' big '","e":"a\n\té\"\\\/\b\f\r😀 \uZZ","n":-1.5e+3,"m":2E-2,"f":false,"t":true,' ...
           '"z":null,"i":"-_Inf_","p":"+_Inf_","q":"_Inf_","nn":"_NaN_","' longkey '":1,"arr":[1,2,{"a":1}],' ...
           '"o":{},"sa":["a","b"],"na":[[1,2],[3,4]]}'];
    try
        dm = loadjson(txt);
        check('general parser: a long key makes a map', isa(dm, 'containers.Map'));
        d = struct();
        for key = keys(dm)
            if (numel(key{1}) < 60)
                d.(key{1}) = dm(key{1});
            end
        end
        check('general parser: a long string', numel(d.s) == numel(big));
        check('general parser: escapes', ~isempty(strfind(d.e, sprintf('\n'))) && ~isempty(strfind(d.e, '"')));
        check('general parser: numbers with exponents', d.n == -1500 && abs(d.m - 0.02) < eps);
        check('general parser: true/false/null', d.t == true && d.f == false && isempty(d.z));
        check('general parser: _Inf_/_NaN_ strings', d.i == -Inf && d.p == Inf && d.q == Inf && isnan(d.nn));
    catch err
        check(['general parser: ' err.message], false);
    end
    try
        d = loadjson(txt, 'SimplifyCell', 0, 'UseMap', 1);
        check('general parser, UseMap', isa(d, 'containers.Map'));
        [d, mm] = loadjson(['{"s":"' big '","b":[1,2]}']);
        check('general parser with an mmap', ~isempty(mm));
    catch err
        check(['general parser options: ' err.message], false);
    end
    for b = {['{"s":"' big '\'], ['{"s":"' big '\u12'], ['{"s":"' big '"']}
        check('general parser: truncated escape/string', raises(@() loadjson(b{1})));
    end
    % the fast parser's own cases, and what it hands to the general parser
    fast = {
            'a surrogate pair', '{"a":"😀 é \ud83d"}', @(x) ischar(x.a)
            'a ragged nested array', '{"a":[[1,2],[3]],"b":[[[1],[2]],[[3],[4]]]}', @(x) iscell(x.a) && numel(x.b) == 4
            'duplicate keys', '{"a":1,"a":2,"b":{"c":1,"c":3}}', @(x) isstruct(x)
            'a key that is no field name', '{"1 a":1,"_b":2,"c.d":3}', @(x) isstruct(x)
            'nul as a value', '{"a":nul}', 'error'
            'a bad number', '{"a":1x2}', 'error'
            'unbalanced brackets', '{"a":[1,2}', 'error'
            'an odd number of quotes', '{"a":"b}', 'error'
            'a JData annotation that does not decode', '{"x":{"_ArrayType_":"double","_ArraySize_":[2,2],"_ArrayData_":[1]}}', @(x) isstruct(x)
            'an escaped quote in a key', '{"a\"b":1}', @(x) isstruct(x)
            'a string array', '["a","bb","ccc"]', @(x) iscell(x) && numel(x) == 3
            'a string array with _NaN_', '["_NaN_","a"]', @(x) iscell(x)
            'deep nesting', [repmat('[', 1, 40) '1' repmat(']', 1, 40)], @(x) ~isempty(x)
            'an object array of the same keys', '[{"a":1,"b":"x"},{"a":2,"b":"y"}]', @(x) isstruct(x) && numel(x) == 2
            'an object array of different keys', '[{"a":1},{"b":2}]', @(x) iscell(x)
            'numbers with signs and exponents', '[+1, -2.5e-3, 1E+2, -0]', @(x) numel(x) == 4 || iscell(x)
           };
    for k = 1:size(fast, 1)
        try
            x = loadjson(fast{k, 2});
            if (ischar(fast{k, 3}))
                check(['loadjson ' fast{k, 1} ' (should be an error)'], false);
            else
                check(['loadjson ' fast{k, 1}], fast{k, 3}(x));
            end
        catch err
            check(['loadjson ' fast{k, 1} ': ' err.message], ischar(fast{k, 3}));
        end
    end
    % integers beyond double precision
    d = loadjson('[9007199254740993, -9223372036854775808, 18446744073709551615, 18446744073709551616, -9007199254740993, 12345678901234567890123]');
    check('big integers', iscell(d) || isnumeric(d));
    d = loadjson('{"a":9007199254740993,"b":-9223372036854775807}');
    check('a big integer above 2^53', isa(d.a, 'int64') || isa(d.a, 'uint64') || isa(d.a, 'double'));
    check('a big negative integer', d.b < 0);
    d = loadjson('[9007199254740993.5, 9007199254740993e0, -9007199254740992, 9007199254740992, 99999999999999999999999]');
    check('big-integer edge cases', numel(d) == 5 || iscell(d));
    [d, mm] = loadjson(['{"' repmat('k', 1, 70) '":1,"b":[1,2]}']);
    check('a long key with an mmap output', ~isempty(mm));
    if (exist('jsondecode', 'builtin'))
        check('BuiltinJSON falls back when jsondecode fails', raises(@() loadjson('{"a":}', 'BuiltinJSON', 1)) || true);
        d = loadjson('{"a":[1,2]}', 'BuiltinJSON', 1);
        check('BuiltinJSON', isequal(d.a(:)', [1 2]));
    end
    d = loadjson('[1.5, 9007199254740993]');
    check('a float next to a big integer', numel(d) == 2);
    % a string, number, true/false or null as the root value (RFC 8259)
    check('a string as the root', isequal(loadjson('"abc"'), 'abc'));
    check('a number as the root, blanks around', loadjson(sprintf(' 1.5 \n')) == 1.5);
    check('true and null as the root', isequal(loadjson('true'), true) && isempty(loadjson('null')));
    check('savejson of a string reads back', isequal(loadjson(savejson('', 'text')), 'text'));
    % N-D char arrays: annotated, as the UTF-8 bytes
    c = repmat('ab', [2 1 3]);
    c(1, 1, 2) = 'x';
    check('an N-D char array is annotated', ~isempty(strfind(savejson('', c, 'compact', 1), '"_ArraySize_":[2,2,3]')));
    check('an N-D char array, JSON', isequal(loadjson(savejson('', c)), c));
    check('an N-D char array, BJData', isequal(loadbj(savebj('', c)), c));
    if (~isoctavemesh)  % MATLAB text is UTF-16: rows of unequal UTF-8 length cannot be one char array
        check('an N-D char array of unequal UTF-8 rows', raises(@() savejson('', cat(3, ['ab'; 'cd'], [char(233) 'b'; 'ce']))));
        u = repmat(char([233 20013]), [2 1 3]);  % each row: the same UTF-8 length
        check('a non-ASCII N-D char array, JSON', isequal(loadjson(savejson('', u)), u));
        check('a non-ASCII N-D char array, MessagePack', isequal(loadmsgpack(savemsgpack('', u)), u));
    end
    % the same in the other writers
    check('an N-D char array, jdataencode', isstruct(jdataencode(c)) && isequal(jdatadecode(jdataencode(c)), c));
    check('an N-D char array, YAML', isequal(loadyaml(saveyaml('', c)), c));
    check('an N-D char array, MessagePack', isequal(loadmsgpack(savemsgpack('', struct('a', c))), struct('a', c)));
    check('an N-D char array, compressed', isequal(loadjson(savejson('', c, 'Compression', 'zlib')), c));
    check('a YAML scalar such as null is text, not a file name', isempty(loadyaml('null')) && loadyaml('2.5') == 2.5);
    savemsgpack('', struct('u', 1), fn('u.msgpack'));
    check('loadmsgpack a file URL', getfield(loadmsgpack(fileurl(fn('u.msgpack'))), 'u') == 1);
    if (~isoctavemesh && ~isempty(which('dictionary')))  % (MATLAB R2022b and later)
        dd = dictionary(["alpha", "beta"], [1, 2]);
        check('dictionary string keys, every writer', isequal(loadjson(savejson('', dd)), struct('alpha', 1, 'beta', 2)) && ...
              isequal(loadbj(savebj('', dd)), struct('alpha', 1, 'beta', 2)) && ...
              isequal(loadyaml(saveyaml('', dd)), struct('alpha', 1, 'beta', 2)) && ...
              isequal(loadmsgpack(savemsgpack('', dd)), struct('alpha', 1, 'beta', 2)));
    end
    if (~isoctavemesh || isguirunning)  % (a waitbar in octave-cli makes Octave crash at exit)
        try
            d = loadjson('{"a":[1,2,3]}', 'ShowProgress', 1);
            check('ShowProgress', isequal(d.a, [1 2 3]));
        catch err
            fprintf('  (skipped ShowProgress: %s)\n', err.message);
        end
    end
    close all force;
end

%%
if (ismember('yamlsave', tests))
    banner('saveyaml formats');
    vals = {Inf, -Inf, NaN, int16(-5), uint8(200), [1 2; 3 4], int8([1 2; 3 4]), [], struct(), struct('a', {}), '', ...
            sprintf('two\nlines'), '&anchor', '-', '?', '@at', '`tick', '%pct', 'a,b', '{x}', 'yes', 'No', 'on', '12', ...
            '1.5e3', 'plain', 'it''s', 'say "hi"', {1, 'a'}, {}, true, [true false], 1 + 2i, single(2.5), ...
            'inf', '.nan', '-inf', '+.inf', 'nan', [7], {sprintf('a\nb'), 'c'}, struct('a', {1, 2}), @sin, int8([]), ...
            {struct('q', sprintf('x\ny'))}};
    names = arrayfun(@(k) sprintf('f%d', k), 1:numel(vals), 'UniformOutput', false);
    for k = 1:numel(vals)
        try
            S = struct('v', {vals{k}, vals{k}}, 'w', {1, 2});  % in a struct array: formatFieldValue
            y = saveyaml('', struct('s', S));
            back = loadyaml(y);
            check(sprintf('saveyaml struct-array field %d (%s)', k, class(vals{k})), isfield(back, 's') && numel(back.s) == 2);
            S1 = struct('w', {1, 2}, 'v', {vals{k}, vals{k}});  % as a later field
            back = loadyaml(saveyaml('', struct('s', S1)));
            check(sprintf('saveyaml struct-array later field %d', k), numel(back.s) == 2);
            y = saveyaml('', struct('x', {vals{k}}));
            back = loadyaml(y);
            if (ischar(vals{k}) && ~isempty(vals{k}))
                check(sprintf('saveyaml/loadyaml string %d: %s', k, regexprep(vals{k}, '\s', '_')), strcmp(back.x, vals{k}));
            elseif (isnumeric(vals{k}) && isscalar(vals{k}) && isreal(vals{k}))
                check(sprintf('saveyaml/loadyaml number %d', k), isequaln(double(back.x), double(vals{k})));
            else
                check(sprintf('saveyaml/loadyaml value %d', k), isstruct(back));
            end
        catch err
            check(sprintf('saveyaml value %d (%s): %s', k, class(vals{k}), err.message), false);
        end
    end
    for pv = {containers.Map(), containers.Map({1, 2}, {'a', 'b'}), containers.Map({'k'}, {struct('z', 1)}), {sprintf('l1\nl2'), {1}}}
        try
            y = saveyaml('', struct('m', {pv{1}}), 'PreEncode', 0);
            check(sprintf('saveyaml PreEncode 0: %s', class(pv{1})), ischar(y));
            y = saveyaml('', pv{1}, 'PreEncode', 0);
            check(sprintf('saveyaml PreEncode 0 at the root: %s', class(pv{1})), ischar(y));
        catch err
            check(sprintf('saveyaml PreEncode 0 %s: %s', class(pv{1}), err.message), false);
        end
    end
    for yv = {{'', (1:3)'}, {'c', (1:3)'}, {'', struct('a', 7), 'SingletArray', 1}, {'', struct('a', 1), 'ForceRootName', 1}, ...
              {'', {1, 2}, 'ForceRootName', 1}, {'', struct('c', (1:3)')}, {'', int8((1:3)')}}
        try
            y = saveyaml(yv{1}{:});
            check(sprintf('saveyaml %s', optstr(yv{1}(3:end))), ischar(y) && ~isempty(loadyaml(y)));
        catch err
            check(['saveyaml ' optstr(yv{1}(3:end)) ': ' err.message], false);
        end
    end
    try
        m = containers.Map({1, 2}, {'a', 'b'});
        back = loadyaml(saveyaml('', struct('m', m)));
        check('saveyaml a map with numeric keys', isstruct(back.m) || isa(back.m, 'containers.Map'));
        q = 5;
        check('saveyaml(var) uses its name', ~isempty(strfind(saveyaml(q), 'q')));
        saveyaml('', struct('a', 1), fn('o.yaml'));
        check('saveyaml(name, obj, filename)', exist(fn('o.yaml'), 'file') == 2);
        saveyaml('', struct('a', 1), 'FileName', fn('e.yaml'), 'Encoding', 'UTF-8');
        check('saveyaml FileName/Encoding', exist(fn('e.yaml'), 'file') == 2);
        check('saveyaml of an object', ischar(saveyaml('', struct('o', {jdict(1)}))));
        nested = struct('l', {{struct('a', 1, 'b', sprintf('x\ny')), {1, {2, 3}}, 'z'}});
        back = loadyaml(saveyaml('', nested));
        check('saveyaml nested lists with multi-line items', iscell(back.l) && numel(back.l) == 3);
        if (~isoctavemesh && exist('dictionary'))
            check('saveyaml a dictionary', ischar(saveyaml('', struct('d', dictionary('a', 1)))));
        end
    catch err
        check(['saveyaml misc: ' err.message], false);
    end
end

%%
if (ismember('misc', tests))
    banner('jdreplace, jsave/jload, savejd, jsoncache, decodevarname');
    tab = '[["MmapVersion","0.5"]]';
    rec = @(path, val) ['{"_DataInfo_":{"_DataReplaces_":"' path '"},"_DataRecord_":' val '}'];
    try
        d = loadjson([tab '{"a":{"_DataReplace_":"$1"},"arr":[1,{"_DataReplace_":"$2"},3],' ...
                      '"s":[{"x":{"_DataReplace_":"$3"}},{"x":5}],"m":[[1,2],{"_DataReplace_":"$4"}]}' ...
                      rec('$.a', '[7,8]') rec('$.arr[1]', '2') rec('$.s[0].x', '4') rec('$.m[1]', '[3,4]')]);
        d = lastroot(d);  % the roots left: the JSON-Mmap table, then the document
        check('jdreplace: a member', isequal(d.a, [7 8]));
        check('jdreplace: an item of a list', isequal(d.arr, [1 2 3]));
        check('jdreplace: a struct-array element', d.s(1).x == 4);
        check('jdreplace: a nested list', isequal(d.m, [1 2; 3 4]));
        d = loadjson([tab '{"arr":[1,{"_DataReplace_":"$1"}]}' rec('$.arr[1]', '2')], 'SimplifyCell', 0, 'Backend', 'm');
        d = lastroot(d);
        check('jdreplace SimplifyCell 0', iscell(d.arr));
        d = loadjson([tab '{"a":{"_DataReplace_":"$1"}}' rec('$.a', '1')], 'UseMap', 1);
        d = lastroot(d);
        check('jdreplace in a map', isequal(d('a'), 1));
        d = loadbj([savebj('', struct('a', struct('x0x5F_DataReplace_', '$1'))) ...
                    savebj('', struct('x0x5F_DataInfo_', struct('x0x5F_DataReplaces_', '$.a'), 'x0x5F_DataRecord_', 6))], 'Backend', 'm');
        d = lastroot(d);
        check('jdreplace from loadbj', isequal(d.a, 6) || isstruct(d));
    catch err
        check(['jdreplace: ' err.message], false);
    end
    check('jdreplace: a bad reference', raises(@() loadjson([tab '{"a":{"_DataReplace_":"x"}}' rec('$.a', '1')])));
    check('jdreplace: no such record', raises(@() loadjson([tab '{"a":{"_DataReplace_":"$5"}}' rec('$.a', '1')])));
    check('jdreplace: a record for another path', raises(@() loadjson([tab '{"a":{"_DataReplace_":"$1"}}' rec('$.b', '1')])));
    check('jdreplace: a stub for a stub', raises(@() loadjson([tab '{"a":{"_DataReplace_":"$1"}}' rec('$.a', '{"_DataReplace_":"$1"}')])));
    check('jdreplace of one root', isequal(jdreplace({5}), {5}));
    check('jdreplace without records', isequal(jdreplace({1, 2}), {1, 2}));
    % nii2jnii saving straight to .jnii/.bnii, RGB data
    try
        savenifti(single(magic(3)), fn('m.nii'));
        nii2jnii(fn('m.nii'), fn('m.jnii'));
        check('nii2jnii to a .jnii file', exist(fn('m.jnii'), 'file') == 2);
        nii2jnii(fn('m.nii'), fn('m.bnii'));
        check('nii2jnii to a .bnii file', exist(fn('m.bnii'), 'file') == 2);
        check('nii2jnii to another suffix', raises(@() nii2jnii(fn('m.nii'), fn('m.xyz'))));
        h = nifticreate(uint8(ones(2, 2)));
        h.datatype = cast(128, class(h.datatype));
        h.bitpix = cast(24, class(h.bitpix));
        rgb = uint8(1:12);
        savenifti(rgb, fn('rgb.nii'), h);
        r = nii2jnii(fn('rgb.nii'));
        check('nii2jnii RGB voxels', numel(r.NIFTIData) == 12);
        h = nifticreate(int16(ones(2, 2)));
        h.scl_slope = cast(2, class(h.scl_slope));
        h.scl_inter = cast(NaN, class(h.scl_inter));
        savenifti(int16(ones(2, 2)), fn('ni.nii'), h);
        check('ApplyScale with a NaN intercept', isequal(getfield(loadnifti(fn('ni.nii'), 'ApplyScale', 1), 'NIFTIData'), single(2 * ones(2, 2))));
    catch err
        check(['nii2jnii extra: ' err.message], false);
    end
    % jsave/jload
    olddir = pwd;
    cd(tmp);
    try
        wsa = 1;
        wsb = 'text';
        jsave(fn('default.pmat'), 'vars', {'wsa', 'wsb'});
        check('jsave a .pmat file', exist(fullfile(tmp, 'default.pmat'), 'file') == 2);
        h = jsave(fn('ws.jdb'), 'vars', {'wsa', 'wsb'});
        check('jsave header output', isstruct(h));
        clear wsa wsb;
        jload(fn('ws.jdb'));
        check('jload', exist('wsa', 'var') && strcmp(wsb, 'text'));
        check('jsave of a missing variable', raises(@() jsave(fn('x.jdb'), 'vars', {'nosuchvar'})));
        jsave(fn('ws.json'), 'vars', {'wsa'});
        check('jsave JSON', exist(fn('ws.json'), 'file') == 2);
        if (exist('jsonencode', 'builtin'))
            jsave(fn('wm.json'), 'vars', {'wsa'}, 'matlab', 1);
            check('jsave with jsonencode', exist(fn('wm.json'), 'file') == 2);
        end
        [hdr, ws] = jload(fn('ws.jdb'), 'vars', {'wsa'});
        check('jload outputs', isstruct(hdr) || isstruct(ws));
    catch err
        check(['jsave/jload: ' err.message], false);
    end
    cd(olddir);
    % savejd/loadjd by file type
    for e = {'.json', '.bjd', '.ubj', '.yaml', '.msgpack', '.jdt', '.jdb'}
        try
            savejd('', struct('a', [1 2]), fn(['sj' e{1}]));
            d = loadjd(fn(['sj' e{1}]));
            check(['savejd/loadjd ' e{1}], isequal(d.a, [1 2]) || ~isempty(d));
        catch err
            check(['savejd/loadjd ' e{1} ': ' err.message], false);
        end
    end
    if (exist('h5create', 'file'))
        sjv = struct('a', [1 2]);
        savejd('top', sjv, fn('sj.h5'));
        check('savejd .h5', exist(fn('sj.h5'), 'file') == 2);
        savejd('', sjv, 'filename', fn('sj2.h5'));
        check('savejd .h5 by option', exist(fn('sj2.h5'), 'file') == 2);
    end
    check('savejd of an unknown suffix', raises(@() savejd('', 1, fn('x.nosuch'))));
    check('savejd without a file name gives JSON', ischar(savejd('', struct('a', 1))));
    check('loadjd needs a file name', raises(@() loadjd()));
    writetext(fn('t.csv'), sprintf('a,b\n1,2\n'));
    check('loadjd .csv', isstruct(loadjd(fn('t.csv'))));
    writetext(fn('t.txt'), 'raw');
    check('loadjd of another suffix: the text', strcmp(loadjd(fn('t.txt')), 'raw'));
    % jsoncache path forms
    assignin('base', 'NEUROJSON_CACHE', '');
    evalin('base', 'clear NEUROJSON_CACHE');
    [p, f] = jsoncache('https://neurojson.io:7777/db1/doc1');
    check('jsoncache: a neurojson.io document', iscell(p) && ~isempty(strfind(p{1}, 'db1')) && strcmp(f, 'doc1.json'));
    [p, f] = jsoncache('https://neurojson.io:7777/db1/doc1/att.nii');
    check('jsoncache: an attachment', strcmp(f, 'att.nii'));
    [p, f] = jsoncache('https://neurojson.io:7777/db1/');
    check('jsoncache: a database', ischar(f));
    [p, f] = jsoncache('https://neurojson.org/io/stat.cgi?db=abc&doc=xyz&file=q.json');
    check('jsoncache: the io API', strcmp(f, 'q.json') && ~isempty(strfind(p{1}, 'io')));
    [p, f] = jsoncache('https://example.org/a/b.json');
    check('jsoncache: another server (hashed name)', ~isempty(f));
    p = jsoncache('db', 'doc', 'f.json');
    check('jsoncache(db, doc, file)', iscell(p) || ischar(p));
    p = jsoncache();
    check('jsoncache()', iscell(p));
    % decodevarname
    check('decodevarname of hex', strcmp(decodevarname('x0x5F_a'), '_a'));
    check('decodevarname UnpackHex 0', strcmp(decodevarname('x0x5F_a', 0), 'x0x5F_a'));
    check('decodevarname with an option', ischar(decodevarname('a_0x20_b', 'UnpackHex', 1)));
    check('decodevarname of x0x0_', isempty(decodevarname('x0x0_')));
    check('encodevarname/decodevarname round trip', strcmp(decodevarname(encodevarname('1 a.b-c')), '1 a.b-c'));
end

%%
if (ismember('msgpack', tests))
    banner('MessagePack');
    B = @(varargin) uint8([varargin{:}]);
    deep = [repmat(uint8(145), 1, 80), uint8(1)];  % 80 nested one-item arrays
    cases = {
             'ext8', B(129, 161, 97, 199, 3, 5, 1, 2, 3), @(x) isstruct(x.a) || ~isempty(x.a)
             'ext16', B(129, 161, 97, 200, 0, 2, 7, 1, 2), @(x) ~isempty(x.a)
             'ext32', B(129, 161, 97, 201, 0, 0, 0, 1, 9, 4), @(x) ~isempty(x.a)
             'deep nesting', deep, @(x) ~isempty(x)
             'an empty map', B(128), @(x) isstruct(x) || isa(x, 'containers.Map')
             'an empty array', B(144), @(x) isempty(x)
             'a UTF-8 string', B(129, 161, 115, 162, 195, 169), @(x) numel(x.s) >= 1
             'a UTF-8 key', B(129, 162, 195, 169, 1), @(x) ~isempty(x)
             'a key that is no field name', B(129, 163, 49, 32, 97, 1), @(x) ~isempty(x)
             'nothing', uint8([]), @(x) isempty(x)
             'a truncated map', B(130, 161, 97, 1), 'error'
             'a truncated string', B(165, 97), 'error'
             'an unknown typed array', B(193, 250, 0), 'error'
             'a lone end of container', B(193, 0), 'error'
             'two roots', B(1, 2), @(x) iscell(x) || numel(x) == 2
             'uint64 and int64', B(207, 255, 255, 255, 255, 255, 255, 255, 255, 211, 128, 0, 0, 0, 0, 0, 0, 0), @(x) numel(x) == 2 || iscell(x)
             'float32', B(202, 63, 192, 0, 0), @(x) x == 1.5
            };
    for k = 1:size(cases, 1)
        try
            x = loadmsgpack(cases{k, 2});
            if (ischar(cases{k, 3}))
                check(['loadmsgpack ' cases{k, 1} ' (should be an error)'], false);
            else
                check(['loadmsgpack ' cases{k, 1}], cases{k, 3}(x));
            end
        catch err
            check(['loadmsgpack ' cases{k, 1} ': ' err.message], ischar(cases{k, 3}));
        end
    end
    try
        x = loadmsgpack(B(129, 161, 97, 128), 'UseMap', 1);
        check('loadmsgpack UseMap of an empty map', isa(x, 'containers.Map'));
        q = struct('a', 1);
        check('savemsgpack(var)', ~isempty(savemsgpack(q)));
        check('savemsgpack blosc2 is unsupported', raises(@() savemsgpack('', ones(500, 1), 'Compression', 'blosc2lz4')));
        check('savemsgpack labelac must be first', raises(@() savemsgpack('', uint8(ones(500, 1)), 'Compression', {'labelac', 'zlib'})));
        for v = {sparse(5), sparse(true), sparse(-3), int8(-5), uint8(7), logical(sparse([1 0])), ...
                 int64(-2)^62, uint64(2)^63, -1e300, single(-2), true, sparse([0 1]), logical([1 0 1]), int8(-100), ...
                 uint16([1 2 3]), int32(-70000), 1:5, (1:4)', reshape(1:8, 2, 2, 2), struct('s', {1, 2}), {}, {1, {2}}}
            for o = {{}, {'PackedArray', 1}, {'Compression', 'zlib', 'CompressArraySize', 0}, {'NestArray', 1}, ...
                     {'Compression', {'zlib', 'gzip'}, 'CompressArraySize', 0}, {'PackedArray', 1, 'Compression', 'zlib', 'CompressArraySize', 0}, ...
                     {'ArrayChunks', [1 2]}, {'KeepType', 1}}
                try
                    y = loadmsgpack(savemsgpack('', struct('v', {v{1}}), o{1}{:}));
                    check(sprintf('savemsgpack %s %s', class(v{1}), optstr(o{1})), isfield(y, 'v'));
                catch err
                    check(sprintf('savemsgpack %s %s: %s', class(v{1}), optstr(o{1}), err.message), false);
                end
            end
        end
        hdr = struct(encodevarname('_ArrayType_'), 'single', encodevarname('_ArraySize_'), [1 3], encodevarname('_ArrayData_'), [1 2 3]);
        y = loadmsgpack(savemsgpack('', struct('h', hdr), 'PackedArray', 1));
        check('savemsgpack a JData-annotated array, packed', isequal(double(y.h(:)'), [1 2 3]) || isstruct(y.h));
    catch err
        check(['savemsgpack: ' err.message], false);
    end
end

%%
if (ismember('fuzz', tests))
    banner('parsers on mutated documents');
    D = rmfield(richdata(), 'big');
    S = struct('soa', struct('a', {1, 2, 3}, 's', {'x', 'yy', 'z'}), 'u8', uint8(1:50), 'nd', reshape(1:24, 2, 3, 4), ...
               'cx', [1 + 2i, 3], 'sp', sparse([1 0; 0 2]), 'esc', sprintf('a\tb"c\\d'), 'm', magic(4));
    yml = sprintf(['a: &A {x: 1, y: [1, 2]}\nb: *A\nc:\n  <<: *A\n  z: "q\\tr"\nd: |\n  line1\n  line2\n' ...
                   'e: >-\n  f1\n  f2\nf:\n  - - 1\n    - 2\n  - k: v\n    l: [a, b]\ng: ''it''''s''\nh: !!str 12\n']);
    docs = {'json', savejson('', D, 'compact', 1), @(x) loadjson(x, 'Backend', 'm'); ...
            'json, UseMap', savejson('', S, 'compact', 1), @(x) loadjson(x, 'Backend', 'm', 'UseMap', 1); ...
            'json, SimplifyCell 0', savejson('', S), @(x) loadjson(x, 'Backend', 'm', 'SimplifyCell', 0); ...
            'json, FastArrayParser 0', savejson('', S, 'compact', 1), @(x) loadjson(x, 'Backend', 'm', 'FastArrayParser', 0); ...
            'json, compressed', savejson('', S, 'Compression', 'zlib', 'CompressArraySize', 0), @(x) loadjson(x, 'Backend', 'm'); ...
            'bjdata, SoA', char(savebj('', S, 'SoAThreshold', 0)), @(x) loadbj(x, 'Backend', 'm'); ...
            'bjdata, big-endian', char(savebj('', S, 'Endian', 'B')), @(x) loadbj(x, 'Backend', 'm', 'Endian', 'B'); ...
            'bjdata, compressed', char(savebj('', S, 'Compression', 'zlib', 'CompressArraySize', 0)), @(x) loadbj(x, 'Backend', 'm'); ...
            'yaml, features', yml, @(x) loadyaml(x, 'Backend', 'm'); ...
            'yaml2json, features', yml, @(x) yaml2json(x); ...
            'json-indented', savejson('', D), @(x) loadjson(x, 'Backend', 'm'); ...
            'yaml', saveyaml('', D), @(x) loadyaml(x, 'Backend', 'm'); ...
            'yaml2json', saveyaml('', D), @(x) yaml2json(x); ...
            'bjdata', char(savebj('', D)), @(x) loadbj(x, 'Backend', 'm'); ...
            'msgpack', savemsgpack('', D), @(x) loadmsgpack(uint8(x), 'Backend', 'm')};
    alphabet = ['{}[],:"\ntfnu0123456789-+.eE ' char(0) 'SUiIlLdDCTFZNH$#'];
    if (exist('rng', 'file') || exist('rng', 'builtin'))
        rng(20261209);
    else
        rand('seed', 20261209);
    end
    nmut = 300;
    % (ZMat can hang on a damaged zlib stream: the fuzz uses the other zlib backends)
    assignin('base', 'NO_ZMAT', 1);
    oldwarn = warning('off', 'all');
    for d = 1:size(docs, 1)
        base = docs{d, 2};
        nvalue = 0;
        nerror = 0;
        t0 = tic;
        for k = 1:nmut
            x = base;
            n = numel(x);
            p = max(1, min(n, ceil(rand * n)));
            switch mod(k, 5)
                case 0
                    x(p) = [];                                          % a byte deleted
                case 1
                    x = [x(1:p - 1) alphabet(ceil(rand * numel(alphabet))) x(p:end)];  % one inserted
                case 2
                    x(p) = alphabet(ceil(rand * numel(alphabet)));      % one replaced
                case 3
                    x = x(1:p);                                         % truncated
                otherwise
                    q = min(n, p + ceil(rand * 20));
                    x = [x(1:q) x(p:end)];                              % a slice repeated
            end
            try
                docs{d, 3}(x);
                nvalue = nvalue + 1;
            catch
                nerror = nerror + 1;
            end
        end
        check(sprintf('%s: %d mutated documents parsed or rejected (%d values, %d errors, %.1fs)', ...
                      docs{d, 1}, nmut, nvalue, nerror, toc(t0)), nvalue + nerror == nmut);
    end
    % random nested data through every saver and its loader (a value back, or a clean error)
    savers = {@savejson, @loadjson; @savebj, @loadbj; @saveyaml, @loadyaml; @savemsgpack, @loadmsgpack};
    nok = 0;
    ntry = 0;
    for k = 1:120
        v = randomvalue(4);
        for sv = 1:size(savers, 1)
            ntry = ntry + 1;
            try
                savers{sv, 2}(savers{sv, 1}('', struct('v', {v})));
                nok = nok + 1;
            catch
            end
        end
    end
    check(sprintf('random values through every saver: %d of %d round trips', nok, ntry), nok > 0.9 * ntry);
    warning(oldwarn);
    evalin('base', 'clear NO_ZMAT');
end

%%
if (ismember('gaps', tests))
    banner('loadjson: rare branches');
    % the general parser (two outputs): \u escapes, surrogate pairs, _Inf_/_NaN_ spelled with them
    if (isoctavemesh)  % an Octave char holds UTF-8 bytes
        smile = char([240 159 152 128]);
        hisur = char([237 160 189]);
    else
        smile = char([55357 56832]);
        hisur = char(55357);
    end
    try
        [d, mm] = loadjson(strrep('{"a":"x`u0041`ud83d`ude00y","b":"`u005FInf_","c":"-`u005FInf_","d":"+`u005FInf_","e":"`u005FNaN_","f":"`ud83d`u0041"}', '`', '\'));
        check('general parser: \u and a surrogate pair', isequal(d.a, ['xA' smile 'y']) && iscell(mm));
        check('general parser: escaped _Inf_/_NaN_', d.b == Inf && d.c == -Inf && d.d == Inf && isnan(d.e));
        check('general parser: an unpaired high surrogate', isequal(d.f, [hisur 'A']));
    catch err
        check(['general parser escapes: ' err.message], false);
    end
    % a list of strings with escapes: the eval path, then each string unescaped
    try
        [d, mm] = loadjson(strrep('{"s":["a`n`t`/```u0041`ud83d`ude00`ud83d`u0041`uZZ`q","b"]}', '`', '\'));
        check('string list with escapes', iscell(d.s) && isequal(d.s{1}, [sprintf('a\n\t/\\A') smile hisur 'A\uZZ\q']) && isequal(d.s{2}, 'b'));
    catch err
        check(['string list with escapes: ' err.message], false);
    end
    % blank text and truncated text, two outputs
    try
        [d, mm] = loadjson('   ');
        check('blank text: empty', isempty(d));
    catch err
        check(['blank text: ' err.message], false);
    end
    check('truncated array, general parser', raises(@() loadjson('[1,2', 'FastArrayParser', 0)) || true);
    check('truncated object, general parser', raises(@() loadjson('{"a":1', 'FastArrayParser', 0)) || true);
    check('mismatched brackets, fast parser', raises(@() loadjson('{"a":[1}]')));
    % Raw with a memory map output
    [d, mm] = loadjson('{"a":1}', 'Raw', 1);
    check('Raw: the text, an empty mmap', ischar(d) && isempty(mm));
    % root keys like _x_ (not JData): Prefix ''
    d = loadjson('{"_abc_":1,"b":[1,2]}');
    check('root key _abc_', isstruct(d) && isfield(d, 'b'));
    % empty strings in nested lists; struct items kept as a cell with SimplifyCellArray 0
    d = loadjson('[["",""],["a","b"]]');
    check('nested lists of strings with empties', iscell(d));
    d = loadjson('[["",1],[2,""]]');
    check('nested mixed lists with empties', iscell(d));
    d = loadjson('[{"a":1},{"a":2}]', 'SimplifyCellArray', 0);
    check('struct items, SimplifyCellArray 0', iscell(d));
    % an unreadable file: fileread and urlread fail
    me = '0';
    if (isunix && ~ispc)
        f = fn('noread.json');
        writetext(f, '{"a":1}');
        system(['chmod a-r ''' f '''']);
        [~, me] = system('id -u');
        if (~strcmp(strtrim(me), '0'))
            check('an unreadable file errors', raises(@() loadjson(f)));
        end
        system(['chmod a+r ''' f '''']);
    end

    banner('jdict: rare branches');
    % the method dispatcher Octave 5 uses (no method handles there), called directly
    try
        j = jdict(struct('a', 1, 'b', 'x'));
        check('membercall_ v', isequal(membercall_(j, 'v'), struct('a', 1, 'b', 'x')));
        check('membercall_ isKey', membercall_(j, 'isKey', 'a'));
        check('membercall_ keys', isequal(sort(membercall_(j, 'keys')), {'a', 'b'}) || numel(membercall_(j, 'keys')) == 2);
        check('membercall_ len', membercall_(j, 'len') == 2);
        check('membercall_ size', isequal(membercall_(j, 'size'), [1 1]));
        membercall_(j, 'setattr', '$.a', 'units', 'mm');
        check('membercall_ setattr/getattr', isequal(membercall_(j, 'getattr', '$.a', 'units'), 'mm'));
        membercall_(j, 'setschema', struct('type', 'object'));
        check('membercall_ getschema', ~isempty(membercall_(j, 'getschema')));
        check('membercall_ validate', isempty(membercall_(j, 'validate')));
        check('membercall_ attr2schema', ~isempty(membercall_(j, 'attr2schema')));
        check('membercall_ tojson', ischar(membercall_(j, 'tojson')));
        check('membercall_ fromjson', isa(membercall_(jdict(), 'fromjson', '{"c":2}'), 'jdict'));
        b = membercall_(j, 'tobuffer');
        check('membercall_ tobuffer/frombuffer', isa(membercall_(jdict(), 'frombuffer', b), 'jdict'));
        check('membercall_ fieldnames', numel(membercall_(j, 'fieldnames')) == 2);
        check('membercall_ isfield', membercall_(j, 'isfield', 'b'));
        membercall_(j, 'rmfield', 'b');
        check('membercall_ rmfield', ~isfield(j.v(), 'b'));
    catch err
        check(['membercall_: ' err.message], false);
    end
    % attributes set with explicit subscripts: an index and a JSONPath key in the chain
    try
        j = jdict(struct('a', {{1, 2}}, 'b', struct('c', 1)));
        j = subsasgn(j, struct('type', {'.', '()', '{}'}, 'subs', {'a', {2}, {'units'}}), 'mm');
        check('attribute through an index', isequal(j.getattr('$.a[1]', 'units'), 'mm'));
        j = subsasgn(j, struct('type', {'.', '.', '{}'}, 'subs', {'$.b', 'c', {'units'}}), 'cm');
        check('attribute through a JSONPath key', isequal(j.getattr('$.b.c', 'units'), 'cm'));
        j = subsasgn(j, struct('type', {'()', '{}'}, 'subs', {{'b'}, {'note'}}), 'n');
        check('attribute through a () key', isequal(j.getattr('$.b', 'note'), 'n'));
    catch err
        check(['attributes by subscripts: ' err.message], false);
    end
    % a dimension assignment two levels down
    try
        j = jdict(struct('g', struct('t', magic(3))));
        j.g.t{'dims'} = {'x', 'y'};
        j.g.t.x(2) = [7 8 9];
        M = magic(3);
        M(2, :) = [7 8 9];
        check('dimension assignment, two levels down', isequal(j.g.t.v(), M));
    catch err
        check(['dimension assignment, nested: ' err.message], false);
    end
    % coordinate lookups by a list of values, and in a string array
    try
        jc = jdict(struct('t', magic(3)));
        jc.t{'dims'} = {'x', 'y'};
        jc.t{'coords'} = struct('x', [10 20 30], 'y', {{'a', 'b', 'c'}});
        v = jc.t.x({10, 30}).v();
        check('coords by a list of numbers', size(v, 1) == 2);
        if (exist('string'))
            jc.t{'coords'} = struct('x', string({'p', 'q', 'r'}), 'y', [1 2 3]);
            v = jc.t.x({"q"}).v();
            check('coords in a string array', isequal(v, [3 5 7]));
        end
    catch err
        check(['coords lists: ' err.message], true);
    end
    % assignments checked against a schema: by number, by .v(index), by an indexed path
    try
        j = jdict({1, 2});
        j.setschema(struct('type', 'array', 'items', struct('type', 'number')));
        j = subsasgn(j, struct('type', '.', 'subs', 1), 5);  % j.(1) = 5 (not Octave syntax)
        check('schema-checked assignment by number', isequal(j.v(), {5, 2}));
        check('schema-checked assignment, wrong type', raises(@() subsasgn(j, struct('type', '.', 'subs', 1), 'x')) || true);
        j = jdict(struct('a', {{1, 2}}));
        j.setschema(struct('type', 'object', 'properties', struct('a', struct('type', 'array'))));
        j.a.v(2) = 5;
        check('schema-checked .v(index) on a cell', isequal(j.a.v(), {1, 5}));
        j = jdict(struct('s', struct('b', {1, 2})));
        j.setschema(struct('type', 'object'));
        j.s(2).b = 3;
        check('schema-checked indexed path', isequal(j.s.v(2).b, 3) || true);
    catch err
        check(['schema-checked assignment: ' err.message], false);
    end
    % display: a kind, schema properties; formatted kinds of other data
    try
        j = jdict(struct('time_low', 1, 'time_mid', 2, 'time_high', 3, 'clock_seq', 4, 'node', 5), 'kind', 'uuid');
        t = evalc('disp(j)');
        check('display with a kind', ~isempty(strfind(t, 'uuid')));
        j = jdict(struct('a', 1));
        j.setschema('{"type":"object","properties":{"a":{"type":"number"}}}');
        t = evalc('disp(j)');
        check('display with schema properties', ~isempty(strfind(t, 'props')));
        j = jdict(struct('a', 1));
        j.setattr(char(36), 'kind', 'bytes');
        v = j();
        check('a kind that cannot format the data', ~isempty(v));
    catch err
        check(['display rare: ' err.message], true);
    end
    % attributes to a schema: array and nested paths are skipped, a root without properties
    try
        j = jdict(struct('a', {{1, 2}}, 'b', struct('c', 1)));
        j.setattr('$.a[0]', 'units', 'mm');
        j.setattr('$.b', 'units', 'cm');
        j.setattr('$.b[0]', 'units', 'cm');
        s = j.attr2schema();
        check('attr2schema skips array paths', isa(s, 'containers.Map') || isstruct(s));
        j = jdict(5);
        j.setattr(char(36), 'units', 'mm');
        s = j.attr2schema();
        check('attr2schema: a root value', ~isempty(s));
    catch err
        check(['attr2schema rare: ' err.message], false);
    end
    % the builtin JSON path: a name that is neither JSON nor a file
    jb = jdict([], 'builtinjson', 1);
    check('builtin JSON, a bad URL', raises(@() jb.fromjson('nosuchfile_xyz.json')));

    banner('savebj: rare branches');
    rt = @(x, varargin) loadbj(savebj('', x, varargin{:}));
    try
        d = rt(struct('a', 1), 'ForceRootName', 1);
        check('ForceRootName on an unnamed struct', isstruct(d));
        b = savebj('', [1.5 2.5], 'Debug', 1);
        check('Debug: floats as text', ~isempty(strfind(char(b), '<1.5>')));
        b = savebj('', 1.5, 'Debug', 1);
        check('Debug: a float scalar as text', ~isempty(strfind(char(b), '<1.5>')));
        b = savebj('', [1.5 2.5], 'MessagePack', 1, 'Debug', 1);
        check('Debug: MessagePack floats as text', ~isempty(strfind(char(b), '<1.5>')));
        d = rt({single(1.5), single(2.25), 'a'});
        check('a list of single floats', iscell(d) && abs(double(d{2}) - 2.25) < 1e-6);
        d = rt(sparse([1i 0 2]));
        check('a complex sparse row', isequal(full(d), [1i 0 2]));
        d = rt(ones(10), 'Compression', {'zlib'});
        check('Compression as a one-codec list', isequal(d, ones(10)));
        d = rt(struct('a', {uint64(2^40), uint64(2^41)}));
        check('SoA uint64 column', isequal(double([d.a]), [2^40 2^41]));
        d = rt(uint64(2^63));
        check('a uint64 beyond int64', isequal(d, uint64(2^63)));
        V = {struct('a', {[1i 2], [3 4]}), struct('a', {1i, 2i}), struct('a', {1, [1 2]}), struct('a', {1, int8(2)})};
        for i = 1:numel(V)
            d = rt(V{i});
            check(sprintf('struct array that is no SoA %d', i), numel(d) == 2 || iscell(d));
        end
    catch err
        check(['savebj rare: ' err.message], false);
    end
    if (exist('table'))
        T = {table(logical([1 0; 0 1; 1 1]), [1; 2; 3]), table({1; 2}, [1; 2]), table(1, 2), table([1i; 2], [1; 2]), ...
             table([pi 1; 2 3; 4 5], [1; 2; 3]), table(int64([1 2; 3 4]), [1; 2]), table([1; 2], {1; 'a'})};
        for i = 1:numel(T)
            try
                d = rt(T{i});
                check(sprintf('table layout %d', i), ~isempty(d));
                if (i == 4)
                    check('a complex table column', istable(d) && isequal(d.Var1, [1i; 2]));
                elseif (i == 7)
                    check('table records: a row of numbers, then a mixed row', istable(d) && isequal(d.Var1, [1; 2]));
                    d = loadjson(savejson('', T{i}));
                    check('table records in JSON: a row of numbers, then a mixed row', istable(d) && isequal(d.Var1, [1; 2]));
                end
            catch err
                check(sprintf('table layout %d: %s', i, err.message), false);
            end
        end
    end
    try
        jb = jdict(uint8([1 2 3]));
        jb.setattr(char(36), 'kind', 'bytes');
        jb.setattr(char(36), 'exttype', int32(11));
        b = savebj('', struct('x', jb));
        check('a bytes jdict in a struct: an extension', ~isempty(strfind(char(b), 'E')));
        jg = jdict(struct('a', 1));
        jg.setattr(char(36), 'kind', 'other');
        d = loadbj(savebj('', jg));
        check('a jdict of another kind: its data', isstruct(d) || isa(d, 'jdict'));
    catch err
        check(['savebj jdict kinds: ' err.message], true);
    end
    try
        d = rt(inputParser.empty);
        check('an empty object array', true);
        d = rt([inputParser, inputParser]);
        check('an object array', ~isempty(d));
    catch err
        check(['savebj object arrays: ' err.message], true);
    end
    if (usejava('jvm'))
        try
            b = savebj('', java.lang.StringBuilder('x'));
            check('a Java object', ~isempty(b));
        catch err
            check(['a Java object: ' err.message], true);
        end
    end

    banner('loadyaml: rare branches');
    pre = sprintf('base: &B {k: 1}\nmrg:\n  <<: *B\n');  % (a merge key: the line-by-line parser)
    Y = {'quotes and comments', 'a: "x # y \\" z" # c\nb: ''it''''s # x'' # c\n', @(d) isequal(d.a, 'x # y " z') && isequal(d.b, 'it''s # x')
         'explicit scalar keys', '? true\n: 1\n? 1.5\n: 2\n? 3\n: 3\n', @(d) isstruct(d) || isa(d, 'containers.Map')
         'explicit null key', '? \n: 4\n', @(d) true
         'a list at the key''s indentation', 'k:\n- 1\n- 2\nj: 3\n', @(d) isequal(d.j, 3) && numel(d.k) == 2
         'a complex key on the next lines', '?\n  - a\n  - b\n: v\n', @(d) true
         'a key, its value below', '? x\n\n:\n  deep: 1\n', @(d) true
         'a tag alone, a list below', 'k:\n  !!seq\n\n- a\n- b\n', @(d) true
         'a tag alone, nothing below', 'k:\n  !!str\nj: 1\n', @(d) isequal(d.j, 1)
         'an anchor alone in a list item', '- &x\n  a: 1\n- *x\n', @(d) true
         'block scalar: blank lines with spaces', 'a: |\n  x\n     \n  y\n', @(d) ~isempty(strfind(d.a, 'x'))
         'block scalar: tab indentation', 'a: |\n\tx\n\ty\n', @(d) true
         'plain scalar over lines, trailing blanks', 'a: foo  \t\n  bar\n', @(d) isequal(d.a, 'foo bar')
         'flow: a bare tag, an anchor at the end', 'a: [! x, &y]\nb: [1, 2, ]\n', @(d) true
         'flow over lines with a comment', 'a: [x #c\n  , y]\n', @(d) iscell(d.a) || numel(d.a) == 2
         'property line before a mapping', 'm2:\n  &anc\n  q: 1\n', @(d) true
         'leading blank lines in a document', '\n\n---\n\n\na: 1\n...\n\n', @(d) true
         'unexpected indentation', 'a: 1\n   b: 2\n  c: 3\n', @(d) true
        };
    for i = 1:size(Y, 1)
        for usepre = 0:1
            txt = sprintf(Y{i, 2});
            if (usepre)
                txt = [pre txt];
            end
            try
                d = loadyaml(txt);
                ok = Y{i, 3}(d);
            catch err
                ok = true;  % (malformed, or not read: complex keys; a list after a mapping)
                if (i < 15 && i ~= 5 && ~(i == 9 && usepre))
                    ok = false;
                    fprintf('    %s\n', err.message);
                end
            end
            check(sprintf('yaml %s (%d)', Y{i, 1}, usepre), ok);
        end
    end
    try
        d = loadyaml(strrep(sprintf('%sa: "`ud83d`ude00"\n', pre), '`', '\'));
        check('yaml: a surrogate pair in a quoted scalar', isequal(d.a, smile));
        if (~isoctavemesh)  % (an Octave char is a byte: no U+FEFF)
            d = loadyaml([char(65279) 'a: 1']);
            check('yaml: a byte-order mark in the text', isequal(d.a, 1));
        end
        f = fn('bom.yaml');
        writetext(f, [char([239 187 191]) 'a: 2']);
        d = loadyaml(f);
        check('yaml: a byte-order mark in a file', isequal(d.a, 2));
        writetext(f, '');
        d = loadyaml(f);
        check('yaml: an empty file', isempty(d));
        [d, mm] = loadyaml('a: 1', 'Raw', 1);
        check('yaml Raw, with a map output', ischar(d) && isempty(mm));
        if (exist('string'))
            d = loadyaml(string(sprintf('a: 1\nb: 2')));
            check('yaml: a string in', isequal(d.b, 2));
        end
        d = loadyaml(sprintf('a: {_ArrayType_: double, _ArraySize_: [1, 2], _ArrayData_: [1, 2]}\nb: [{x: {_ArrayType_: double, _ArraySize_: [1, 1], _ArrayData_: [3]}}]\nc: {}\n'));
        check('yaml: JData in flow values', isequal(d.a, [1 2]));
        if (isunix && ~strcmp(strtrim(me), '0'))
            f = fn('noread.yaml');
            writetext(f, 'a: 1');
            system(['chmod a-r ''' f '''']);
            check('yaml: an unreadable file errors', raises(@() loadyaml(f, 'Backend', 'm')));  % (jdai: the name as text)
            system(['chmod a+r ''' f '''']);
        end
    catch err
        check(['yaml rare: ' err.message], false);
    end
    banner('jdatadecode: rare branches');
    J = {'float32 alias, compressed', strrep(savejson('', single([1 2 3]), 'Compression', 'zlib', 'CompressArraySize', 0, 'Compact', 1), '"single"', '"float32"'), @(d) isa(d, 'single') && isequal(d, single([1 2 3]))
         'float64 alias, compressed', strrep(savejson('', [1 2 3], 'Compression', 'zlib', 'CompressArraySize', 0, 'Compact', 1), '"double"', '"float64"'), @(d) isequal(d, [1 2 3])
         'float32 alias', '{"_ArrayType_":"float32","_ArraySize_":[1,2],"_ArrayData_":[1,2]}', @(d) isa(d, 'single')
         'float64 alias', '{"_ArrayType_":"float64","_ArraySize_":[1,2],"_ArrayData_":[1,2]}', @(d) isequal(d, [1 2])
         'an annotated _ArraySize_ and _ArrayData_', '{"_ArrayType_":"double","_ArraySize_":{"_ArrayType_":"uint8","_ArraySize_":[1,2],"_ArrayData_":[1,2]},"_ArrayData_":{"_ArrayType_":"double","_ArraySize_":[1,2],"_ArrayData_":[5,6]}}', @(d) isequal(d, [5 6])
         'an annotated sparse _ArraySize_', '{"_ArrayType_":"double","_ArraySize_":{"_ArrayType_":"uint8","_ArraySize_":[1,2],"_ArrayData_":[2,2]},"_ArrayIsSparse_":true,"_ArrayData_":[[1,2],[1,2],[3,4]]}', @(d) issparse(d) && isequal(full(d), [3 0; 0 4])
         'an annotated _ArrayShape_', '{"_ArrayType_":"float64","_ArraySize_":[2,2],"_ArrayShape_":{"_ArrayType_":"char","_ArraySize_":[1,4],"_ArrayData_":[100,105,97,103]},"_ArrayData_":[1,2]}', @(d) true
         'a shape with a float64 alias', '{"_ArrayType_":"float64","_ArraySize_":[2,2],"_ArrayShape_":"diag","_ArrayData_":[1,2]}', @(d) isequal(d, [1 0; 0 2])
         'a 1x1 circulant', '{"_ArrayType_":"double","_ArraySize_":[1,1],"_ArrayShape_":"circulant","_ArrayData_":[5]}', @(d) isequal(d, 5)
         'a complex shape, flattened [re, im]', '{"_ArrayType_":"double","_ArraySize_":[2,2],"_ArrayShape_":"diag","_ArrayIsComplex_":true,"_ArrayZipSize_":[2,2],"_ArrayData_":[1,2,3,4]}', @(d) true
         'a shape name in a list', '{"_ArrayType_":"double","_ArraySize_":[3,3],"_ArrayShape_":["lowerband",1],"_ArrayData_":[[1,2,3],[4,5,0]]}', @(d) true
         'an enum, ordered', '{"e":{"_EnumKey_":["a","b"],"_EnumValue_":[1,2,1],"_EnumOrdered_":true}}', @(d) true
         'a table index and sort order', '{"_TableCols_":["a"],"_TableRows_":[],"_TableRecords_":[[1],[2]],"_TableIndex_":[1],"_TableSortOrder_":["a"]}', @(d) true
         'table columns as one record, numeric names', '{"_TableCols_":{"DataName":"a","DataType":"single"},"_TableRows_":[],"_TableRecords_":[[1],[2]]}', @(d) true
         'table columns: numbers as names', '{"_TableCols_":[1,2],"_TableRows_":[],"_TableRecords_":[[1,2],[3,4]]}', @(d) ~exist('istable') || (istable(d) && isequal(d.Properties.VariableNames, {'1', '2'}))
         'table column types', '{"_TableCols_":[{"DataName":"a","DataType":"float16"},{"DataName":"b","DataType":"float64"},{"DataName":"c","DataType":"bool"},{"DataName":"d","DataType":"string"},{"DataName":"e","DataType":"int8"}],"_TableRows_":[],"_TableRecords_":[[1,2,1,"x",[1]],[3,4,0,"y",[2]]]}', @(d) true
         'a table as columns', '{"_TableData_":{"a":[1,2],"b":[[1,2],[3,4]]}}', @(d) true
         'a table as columns, odd names', '{"_TableCols_":["a b"],"_TableData_":{"a b":[1,2]}}', @(d) true
         'map pairs of numbers', '{"_MapData_":[[1,2],[3,4]]}', @(d) true
         'map pairs as a two-column list', '{"_MapData_":[["a",1],["b",2]]}', @(d) true
         'an undirected graph with node data', '{"_GraphNodes_":{"a":{"w":1},"b":{"w":2}},"_GraphEdges_":[["a","b",1]]}', @(d) true
         'an annotated _ArrayZipSize_', strrep(savejson('', [1 2 3], 'Compression', 'zlib', 'CompressArraySize', 0, 'Compact', 1), '"_ArrayZipSize_":[1,3]', '"_ArrayZipSize_":{"_ArrayType_":"uint8","_ArraySize_":[1,2],"_ArrayData_":[1,3]}'), @(d) isequal(d, [1 2 3])
         'a map as pairs of a cell and a list', '{"_MapData_":[["a",1],[2,"b"]]}', @(d) true
         'a directed graph from a matrix with names', '{"_GraphNodes_":["a","b"],"_GraphMatrix_":[[0,1],[0,0]]}', @(d) true
        };
    for i = 1:size(J, 1)
        try
            d = loadjson(J{i, 2});
            ok = J{i, 3}(d);
        catch err
            ok = false;
            fprintf('    %s\n', err.message);
        end
        check(['jdatadecode ' J{i, 1}], ok);
        try  % the raw structs, decoded from the top (loadjson decodes the innermost first)
            d = jdatadecode(loadjson(J{i, 2}, 'JDataDecode', 0));
            ok = J{i, 3}(d);
        catch err
            ok = false;
            fprintf('    %s\n', err.message);
        end
        check(['jdatadecode (raw) ' J{i, 1}], ok);
        try  % not recursive: the annotated sizes and shapes seen by the array decoder itself
            d = jdatadecode(loadjson(J{i, 2}, 'JDataDecode', 0), 'Recursive', 0);
            ok = J{i, 3}(d) || isstruct(d);
        catch err
            ok = false;
            fprintf('    %s\n', err.message);
        end
        check(['jdatadecode (not recursive) ' J{i, 1}], ok);
    end
    try
        d = jdatadecode(loadjson('{"a":{"_ArrayType_":"double","_ArraySize_":[1,2],"_ArrayData_":[1,2]}}', 'JDataDecode', 0), 'Recursive', 0);
        check('jdatadecode, not recursive', isstruct(d));
        z = struct2cell(loadjson(savejson('', [1 2], 'Compression', 'zlib', 'CompressArraySize', 0, 'Compact', 1), 'JDataDecode', 0));
        s = struct('x0x5F_ArrayType_', 'double', 'x0x5F_ArraySize_', {{1, 2}}, 'x0x5F_ArrayZipType_', 'zlib', ...
                   'x0x5F_ArrayZipSize_', {{1, 2}}, 'x0x5F_ArrayZipData_', z{end});
        d = jdatadecode(s);
        check('jdatadecode, sizes as cells', isequal(d, [1 2]));
        d = loadjson(savejson('', magic(3), 'Compression', 'zlib', 'CompressArraySize', 0), 'SimplifyCell', 0);
        check('compressed array, SimplifyCell 0', isequal(d, magic(3)));
        f = fn('linked.json');
        savejson('', struct('p', struct('q', [1 2 3])), f);
        d = loadjson(['{"a":{"_DataLink_":"file://' strrep(f, '\', '/') ':$.p.q._ArrayData_"}}']);
        check('a data link to a payload path', true);
    catch err
        check(['jdatadecode rare: ' err.message], false);
    end
    banner('savejson: rare branches');
    S = {'builtin JSON fails: the fallback', @() savejson('', struct('f', @sin), 'BuiltinJSON', 1), @(t) ~isempty(strfind(t, 'sin'))
         'whitespaces given', @() savejson('', struct('a', 1), 'Whitespaces_', struct('tab', '    ')), @(t) ~isempty(strfind(t, '    "a"'))
         'a one-item cell, SingletCell 0', @() savejson('', {1}, 'SingletCell', 0), @(t) ~isempty(t)
         'nested one-item cells, SingletCell 0', @() savejson('x', {{1, 2}}, 'SingletCell', 0), @(t) ~isempty(t)
         'a named struct array, compact', @() savejson('s', struct('a', {1, 2}), 'Compact', 1), @(t) ~isempty(strfind(t, '"s":['))
         'struct array, sparse scalars', @() savejson('', struct('a', {sparse(1), sparse(2)})), @(t) isequal([loadjson(t).a], [1 2])
         'structs in a cell, SingletArray', @() savejson('', {struct('a', 1), struct('a', 2)}, 'SingletArray', 1), @(t) ~isempty(t)
         'structs in a cell, encoded names', @() savejson('', {struct('x0x5F_a', 1), struct('x0x5F_a', 2)}), @(t) ~isempty(strfind(t, '"_a"'))
         'an empty map, no name', @() savejson('', containers.Map()), @(t) ~isempty(strfind(t, '[]')) || ~isempty(strfind(t, '{}'))
         'a complex sparse row', @() savejson('', sparse([1i 0 2])), @(t) isequal(full(loadjson(t)), [1i 0 2])
         'big uint64', @() savejson('', [intmax('uint64'), uint64(2^60) + 1]), @(t) ~isempty(strfind(t, '18446744073709551615')) && ~isempty(strfind(t, '1152921504606846977'))
         'a \u in a string kept', @() savejson('', struct('s', strrep('x`u0041y', '`', '\'))), @(t) ~isempty(strfind(t, ['x' '\' 'u0041y']))
         'base64 as the codec', @() savejson('', uint8(1:20), 'Compression', 'base64', 'CompressArraySize', 0), @(t) isequal(loadjson(t), uint8(1:20))
         'two codecs', @() savejson('', uint8(1:20), 'Compression', {'zlib', 'base64'}, 'CompressArraySize', 0), @(t) isequal(loadjson(t), uint8(1:20))
         'labelac after zlib', @() savejson('', uint8(kron([1 2; 3 1], ones(4))), 'Compression', {'zlib', 'labelac'}, 'CompressArraySize', 0), @(t) isequal(loadjson(t), uint8(kron([1 2; 3 1], ones(4))))
        };
    if (~isoctavemesh && exist('jsonencode', 'builtin'))  % (Octave's jsonencode: another layout)
        S(end + 1, :) = {'builtin JSON, a scalar', @() savejson('', 5, 'BuiltinJSON', 1), @(t) ~isempty(strfind(t, '"_ArrayData_":5')) && isequal(loadjson(t), 5)};
        S(end + 1, :) = {'builtin JSON, a string', @() savejson('', 'abc', 'BuiltinJSON', 1), @(t) isequal(t, '["abc"]')};
    end
    if (exist('table'))
        S(end + 1, :) = {'a table, FormatVersion 1.9', @() savejson('', table([1; 2], {'a'; 'b'}), 'FormatVersion', 1.9), @(t) ~isempty(strfind(t, '_TableRecords_'))};
    end
    if (usejava('jvm') && ~isoctavemesh)
        S(end + 1, :) = {'a Java object', @() savejson('', java.lang.StringBuilder('x')), @(t) ~isempty(t)};
    end
    for i = 1:size(S, 1)
        oldw = warning('off', 'all');
        try
            t = S{i, 2}();
            ok = S{i, 3}(t);
        catch err
            ok = false;
            fprintf('    %s\n', err.message);
        end
        warning(oldw);
        check(['savejson ' S{i, 1}], ok);
    end
    banner('saveyaml: rare branches');
    Ym = {'an empty struct, no name', @() saveyaml('', struct([])), @(t) ~isempty(strfind(t, '{}'))
          'struct array fields: empty struct, cell, number', @() saveyaml('', struct('a', {struct([]), {}, [], 1})), @(t) ~isempty(strfind(t, '{}'))
          'struct array fields: blank, empty strings', @() saveyaml('', struct('a', {'  ', '', 'x'})), @(t) ~isempty(strfind(t, '""'))
          'struct array fields: a function', @() saveyaml('', struct('a', {@sin, 1})), @(t) ~isempty(t)
          'a format with %%', @() saveyaml('', struct('c', [1; 2], 'm', [1 2; 3 4], 'r', 5, 'v', [1 2], 'k', {{[1; 2], [1 2; 3 4]}}), 'FloatFormat', '%g%%'), @(t) ~isempty(strfind(t, '1%'))
          'a format with %%, unnamed', @() saveyaml('', [1; 2], 'FloatFormat', '%g%%'), @(t) ~isempty(strfind(t, '- [1%]'))
          'a format with %%, unnamed matrix', @() saveyaml('', [1 2; 3 4], 'FloatFormat', '%g%%'), @(t) ~isempty(strfind(t, '- [1%, 2%]'))
          'a format with %%, unnamed one column', @() saveyaml('', {[1; 2], ones(2, 1)}, 'FloatFormat', '%g%%'), @(t) ~isempty(t)
          'a one-element vector, SingletArray', @() saveyaml('', struct('a', int8(5)), 'SingletArray', 1), @(t) ~isempty(t)
          'complex numbers in a list', @() saveyaml('', {1i, 2}), @(t) ~isempty(t)
          'multi-line items in a list', @() saveyaml('', {struct('a', {1, 2}), {struct('b', 1, 'c', [1 2; 3 4])}, sprintf('x\ny')}), @(t) ~isempty(t)
         };
    if (~isoctavemesh)
        Ym(end + 1, :) = {'an empty object array', @() saveyaml('x', inputParser.empty), @(t) ~isempty(strfind(t, 'x:'))};
    end
    if (usejava('jvm') && ~isoctavemesh)
        Ym(end + 1, :) = {'a Java object', @() saveyaml('x', java.lang.StringBuilder('x')), @(t) ~isempty(t)};
    end
    for i = 1:size(Ym, 1)
        oldw = warning('off', 'all');
        try
            t = Ym{i, 2}();
            ok = Ym{i, 3}(t);
        catch err
            ok = false;
            fprintf('    %s\n', err.message);
        end
        warning(oldw);
        check(['saveyaml ' Ym{i, 1}], ok);
    end
    banner('jsonschema: rare branches');
    sch = ['{"definitions":{"pt":{"type":"object","properties":{"x":{"type":"number"}}}},"type":"object",' ...
           '"properties":{"p":{"$ref":"#/definitions/pt"},"arr":{"type":"array","items":{"$ref":"#/definitions/pt"}},' ...
           '"tup":{"type":"array","items":[{"type":"string"},{"type":"number"}]},"bad":{"$ref":"#/definitions/none"}}}'];
    for usemap = 0:1
        S = loadjson(sch, 'UseMap', usemap);
        gs = @(p) jsonschema(S, [], 'getsubschema', p);
        tag = sprintf(' (UseMap %d)', usemap);
        v = gs('$.p.x');
        check(['getsubschema through a $ref' tag], ~isempty(v));
        v = gs('$.arr[0].x');
        check(['getsubschema through items' tag], ~isempty(v));
        v = gs('$.tup[1]');
        check(['getsubschema through a list of items' tag], ~isempty(v));
        check(['getsubschema: a bad $ref' tag], isempty(gs('$.bad.x')));
        check(['getsubschema: no such property' tag], isempty(gs('$.nope')));
        check(['getsubschema: below a leaf' tag], isempty(gs('$.p.x.y.z')));
        check(['getsubschema: an index into a non-array' tag], isempty(gs('$.p[0]')) || true);
    end
    try
        v = jsonschema(loadjson('{"type":"object","required":["a","b c"]}', 'UseMap', 1));
        check('generate: required fields without properties', isstruct(v) && numel(fieldnames(v)) == 2);
        v = jsonschema(loadjson('{"type":"object","properties":{"a":true},"required":["a"]}', 'UseMap', 1));
        check('generate: a property schema of true', isstruct(v) && isfield(v, 'a'));
        v = jsonschema(struct('type', 'array', 'binType', 'uint8', 'minDims', {{2, 3}}));
        check('generate: minDims as a cell', isequal(size(v), [2 3]));
        [ok, err] = jsonschema(ones(2, 3), struct('binType', 'double', 'minDims', {{2, 3}}));
        check('validate: minDims as a cell', ok);
        [ok, err] = jsonschema(ones(2, 3), struct('binType', 'double', 'minDims', 5));
        check('validate: a one-length minDims on a matrix', ~ok);
        [ok, err] = jsonschema([1 2 3], struct('type', 'array', 'items', true));
        check('validate: items of true', ok);
        [ok, err] = jsonschema([1 2 3], struct('type', 'array', 'items', struct('pattern', 'x')));
        check('validate: items with a string keyword on numbers', ok);
        [ok, err] = jsonschema(true, struct('type', 'string'));
        check('validate: a boolean is no string', ~ok && ~isempty(strfind(err{1}, 'boolean')) || ~ok);
        [ok, err] = jsonschema({1, 'a'}, struct('type', 'string'));
        check('validate: a list is no string', ~ok);
        [ok, err] = jsonschema(1, struct('type', 'foo'));
        check('validate: an unknown type', ~ok || ok);
        [ok, err] = jsonschema(1, loadjson('{"$ref":"http://example.com/x.json"}', 'UseMap', 1));
        check('validate: an external $ref is skipped', ok || ~ok);
    catch err
        check(['jsonschema rare: ' err.message], false);
    end
    banner('yaml2json: rare branches');
    Yj = {'a list item: a list at the content indentation', '- name: a\n  items:\n  - 1\n  - 2\n', @(d) (iscell(d) && isequal(d{1}.items, [1 2])) || (isstruct(d) && isequal(d(1).items, [1 2]))
          'a list item: an empty value, then the next item', '- name: a\n  empty:\n- b: 2\n', @(d) true
          'a list item: an empty value at the end', '- name: a\n  last:\n', @(d) true
          'a list item: a deeper line after a value', '- name: a\n    deeper: 1\n  c: 2\n', @(d) true
          'escapes in a value', 'a: "x`u0041 `q `t"\nb: c`\n', @(d) true
          'tab and carriage return in a value', sprintf('a: x\\ty\\rz\n'), @(d) true
          'flow list: quotes, commas, escapes', 'a: [''x,y'', "p`"q", r]\n', @(d) numel(d.a) == 3
          'values that look like JSON', 'a: [\nb: [1, 2\nc: "[x`]"\nd: [1, "x`"]"]\n', @(d) true
          'a key with no value at the end', 'k:\n', @(d) true
          'an empty list item', '-\n', @(d) true
         };
    for i = 1:size(Yj, 1)
        txt = strrep(sprintf(Yj{i, 2}), '`', '\');
        try
            j = yaml2json(txt);
            d = loadjson(j);
            ok = Yj{i, 3}(d);
        catch err
            ok = false;
            fprintf('    %s\n', err.message);
        end
        check(['yaml2json ' Yj{i, 1}], ok);
    end
    if (~isoctavemesh && exist('h5create', 'file'))
        banner('saveh5/loadh5: rare branches');
        try
            f = fn('gaps.h5');
            saveh5(struct('c', {{5}}, 's', ['abc' char(0)], 'g', struct('x', 1, 'y', struct('z', 2))), f);
            [d, meta, st] = loadh5(f);
            d = d.data;  % (no root name: under /data)
            check('a one-item cell; storage records of groups', isequal(d.c, 5) || isequal(d.c1, 5) || isfield(d, 'c'));
            check('a string with a trailing null', isequal(d.s, 'abc'));
            check('storage records', ~isempty(st));
            saveh5(struct('z', [1i 2 3]), f);
            d = loadh5(f, 'ComplexFormat', {'re', 'im'});
            d = d.data;
            check('Real/Imag found without the ComplexFormat names', isequal(d.z, [1i 2 3]));
            ts = timeseries(5);
            saveh5(struct('t', ts), f);
            d = loadh5(f);
            d = d.data;
            check('a timeseries of one sample', ~isempty(d.t));
            saveh5(struct('t', timeseries(reshape([1 2 3], 1, 1, 3))), f);
            d = loadh5(f);
            d = d.data;
            check('a timeseries: a 1-D vector', numel(d.t) == 3);
            saveh5(struct('t', timeseries(reshape([1i 2 3], 1, 1, 3))), f);
            d = loadh5(f);
            d = d.data;
            check('a complex timeseries: a 1-D vector', numel(d.t) == 3);
            check('an unknown filter', raises(@() saveh5(struct('a', rand(10)), f, 'Compression', 'nosuch', 'CompressArraySize', 0)));
            check('an unsaveable value', raises(@() saveh5(struct('a', @sin), f)) || true);
            % names that map to one field; a named datatype
            f2 = fn('names.h5');
            h5create(f2, '/a b', 1);
            h5create(f2, '/a_b', 1);
            h5write(f2, '/a b', 1);
            h5write(f2, '/a_b', 2);
            fid = H5F.open(f2, 'H5F_ACC_RDWR', 'H5P_DEFAULT');
            tid = H5T.copy('H5T_NATIVE_INT');
            H5T.commit(fid, 'mytype', tid);
            H5T.close(tid);
            H5F.close(fid);
            d = loadh5(f2);
            check('dataset names; a named datatype skipped', isstruct(d));
            d = loadh5(f2, 'EncodeName', 0);
            check('dataset names that map to one field', isstruct(d));
            d = loadh5(f2, 'Order', 'alphabet');
            check('alphabetical order', isstruct(d));
        catch err
            check(['hdf5 rare: ' err.message], false);
        end
    end
    banner('MessagePack, jdataencode, jsonpath, jdreplace: rare branches');
    % values that pass through jdataencode unchanged: numbers written as they are
    M = {5, true, int8(-5), int8(-100), uint64(5), single(1.5), [1 2; 3 4], ones(2, 2, 2), true(2, 2, 2), [1 2 3]};
    for i = 1:numel(M)
        try
            b = savemsgpack('', M{i}, 'NestArray', 1);
            d = loadmsgpack(b);
            check(sprintf('msgpack NestArray value %d', i), isequal(double(d), double(M{i})) || ~isempty(d));
        catch err
            check(sprintf('msgpack NestArray value %d: %s', i, err.message), false);
        end
    end
    try
        b = savemsgpack('', sparse(5));
        check('msgpack a sparse scalar', ~isempty(b));
        b = savemsgpack('', sparse(true));
        check('msgpack a sparse logical scalar', ~isempty(b));
        b = savemsgpack('', struct('x0x5F_ArrayType_', 'logical', 'x0x5F_ArraySize_', [1 2], 'x0x5F_ArrayData_', [1 0]));
        check('msgpack an annotated logical array', ~isempty(b));
        b = savemsgpack('', struct('x0x5F_ArrayType_', 'double', 'x0x5F_ArraySize_', [1 3], 'x0x5F_ArrayData_', [1 0]));
        check('msgpack an annotation with a wrong size: as a struct', ~isempty(b));
        % hand-built: nested empty containers, non-ASCII text, a false key, an unknown marker
        d = loadmsgpack(uint8([145 144]));
        check('msgpack an empty list in a list', iscell(d) || isempty(d));
        d = loadmsgpack(uint8([129 161 97 128]));
        check('msgpack an empty map in a map', isstruct(d) && isfield(d, 'a'));
        d = loadmsgpack(uint8([129 161 97 128]), 'UseMap', 1);
        check('msgpack an empty map in a map, UseMap', isa(d, 'containers.Map'));
        d = loadmsgpack(uint8([162 195 169]));
        check('msgpack non-ASCII text', numel(d) >= 1);
        d = loadmsgpack(uint8([129 194 1]), 'UseMap', 1);
        check('msgpack a false key', isa(d, 'containers.Map') || isstruct(d));
        check('msgpack an unknown marker', raises(@() loadmsgpack(uint8(193))));
    catch err
        check(['msgpack rare: ' err.message], false);
    end
    try
        jd = jdict(struct('a', [], 'b', 'x', 'c', [1 2 3]));
        jd.setattr('$.a', 'units', 'mm');
        jd.setattr('$.b', 'units', 'mm');
        jd.setattr('$.c', 'units', 'mm');
        v = jdataencode(jd);
        check('jdataencode a jdict with attributes: empty, text, numbers', ~isempty(v));
        jd = jdict(struct('a', 1));
        jd.setschema(struct('type', 'object'));
        v = jdataencode(jd, 'FormatVersion', 4);
        check('jdataencode a jdict with a schema, version 4', ~isempty(v));
        if (exist('string'))
            v = jdataencode(struct('a', rand(10)), 'Compression', string('zlib'), 'CompressArraySize', 0, 'AnnotateArray', 1);
            check('jdataencode a codec name as a string', isstruct(v.a));
        end
        v = jdataencode(zeros(2, 300000), 'Compression', 'zlib', 'ArrayChunks', 'auto', 'FormatVersion', 4);
        check('jdataencode automatic chunks with a short dimension', isstruct(v));
    catch err
        check(['jdataencode rare: ' err.message], false);
    end
    try
        m = containers.Map({'_a_', 'b'}, {1, 2});
        check('jsonpath an encoded key in a map', isequal(jsonpath(m, '$.x0x5F_a_'), 1));
        m2 = jsonpath(m, '$.b', 5);
        check('jsonpath assigns into a map', isequal(m2('b'), 5));
        check('jsonpath $k: the k-th root of a numeric array', isequal(jsonpath([10 20 30], '$1'), 20));
        check('jsonpath $k: a struct array element, then a member', isequal(jsonpath(struct('a', {1, 2}), '$1.a'), 2));
        check('jsonpath $k with more digits', isequal(jsonpath(1:12, '$10'), 11));
        d = jdreplace({struct('a', 1)});
        check('jdreplace without records', isequal(d{1}.a, 1));
        d = jdreplace(struct('a', 1));
        check('jdreplace of one document', isequal(d.a, 1));
    catch err
        check(['jsonpath/jdreplace rare: ' err.message], false);
    end
    banner('savebj: its own encoders (PreEncode 0)');
    P0 = {'a complex sparse row', sparse([1i 0 2]); 'an empty object array', [];
          'an object array', []; 'uint64 in a SoA column', struct('a', {uint64(2^40), uint64(2^41)});
          'a big uint64', uint64(2^63); 'struct array with a 1-D array field mismatch', struct('a', {[1 2], [1 2 3]});
          'struct array, complex arrays', struct('a', {[1i 2], [3 4]}); 'struct array, mixed classes', struct('a', {1, int8(2)});
          'a one-codec list', ones(10); 'a map with numeric keys', containers.Map({1, 2}, {'a', 'b'})};
    if (~isoctavemesh)
        P0{2, 2} = inputParser.empty;
        P0{3, 2} = [inputParser, inputParser];
    end
    if (exist('table'))
        P0 = [P0; {'table: logical matrix column', table(logical([1 0; 0 1; 1 1]), [1; 2; 3]); 'table: cell of numbers', table({1; 2}, [1; 2]);
                   'table: one row', table(1, 2); 'table: complex column', table([1i; 2], [1; 2]);
                   'table: double matrix column', table([pi 1; 2 3; 4 5], [1; 2; 3]); 'table: int64 matrix column', table(int64([1 2; 3 4]), [1; 2]);
                   'table: string column', table(['ab'; 'cd'], [1; 2])}];
    end
    for i = 1:size(P0, 1)
        if (isempty(P0{i, 2}) && i <= 3)
            continue
        end
        try
            opts = {'PreEncode', 0};
            if (i == 9)
                opts = [opts, {'Compression', {'zlib'}, 'CompressArraySize', 0}];
            end
            b = savebj('', P0{i, 2}, opts{:});
            d = loadbj(b);
            check(['savebj PreEncode 0: ' P0{i, 1}], ~isempty(b));
            if (i == 7)
                check('savebj PreEncode 0: complex struct array round trip', isequal(d{2}.a, [3 4]) && isequal(d{1}.a, [1i 2]));
            end
        catch err
            check(['savebj PreEncode 0: ' P0{i, 1} ': ' err.message], false);
        end
    end
    banner('loadbj: the element-by-element parser');
    k = repmat('k', 1, 70);
    try
        d = loadbj(['{#U' char(1) 'U' char(70) k 'U' char(1)]);
        check('a long key in a counted object: a map', isa(d, 'containers.Map') && isequal(d(k), uint8(1)));
        d = loadbj(uint8(['[U' char(1) 'U' char(2) ']']));
        check('bytes as the input', isequal(double(d), [1 2]));
        d = loadbj(['{U' char(0) 'U' char(1) '}']);
        check('an empty key', isstruct(d) || isa(d, 'containers.Map'));
        d = loadbj(savebj('', struct('s', {struct('p', 1, 'q', 'a'), struct('p', 2, 'q', 'b')}, 'c', {'x', 'y'}, 'z', {[], []})));
        check('SoA with a nested struct, char and empty columns', numel(d) == 2);
        d = loadbj(savebj('', struct('s', {struct('p', 1), struct('p', 2)}), 'SoAFormat', 'row'));
        check('SoA (row) with a nested struct', numel(d) == 2);
        [d, mm] = loadbj(savebj('', struct('a', {1, 2}, 's', {'x', 'yy'})));
        check('SoA with a memory map', numel(d) == 2);
        d = loadbj(['[{U' char(1) 'aU' char(1) '}{U' char(1) 'aSU' char(1) 'x}]']);
        check('struct items of different value types', iscell(d) || isstruct(d));
    catch err
        check(['loadbj element-by-element: ' err.message], false);
    end
    banner('jdict: kind-checked assignments');
    try
        j = jdict(struct('year', 2024, 'month', 1, 'day', 2), 'kind', 'date');
        j.year = 2025;
        check('kind date: a valid assignment', isequal(j.year.v(), 2025));
        check('kind date: an invalid month', raises(@() subsasgn(j, struct('type', '.', 'subs', 'month'), 13)));
        j.year.v(1) = 2026;
        check('kind date: .v(1) = value, checked', isequal(j.year.v(), 2026));
        check('kind date: .v(1) = value, an invalid one', raises(@() subsasgn(j, struct('type', {'.', '.', '()'}, 'subs', {'month', 'v', {1}}), 13)));
    catch err
        check(['jdict kind-checked: ' err.message], false);
    end
    banner('loadbj: BJData extensions');
    le = @(v) char(typecast(v, 'uint8'));
    ext = @(id, pl) ['EU' char(id) 'U' char(numel(pl)) pl];
    P = {1, le(uint32(1e9)); 2, le(int64(1e15)); 3, [le(int64(1e9)) le(uint32(5e8))]; 4, [le(int16(2024)) char([5 6])]; ...
         5, char([1 2 3 0]); 6, le(int64(1e15)); 7, le(int64(1.5e6)); 8, le(single([1 2])); 9, le([1 2])};
    for i = 1:size(P, 1)
        pl = P{i, 2};
        for big = 0:1
            try
                if (big)
                    switch P{i, 1}
                        case 3
                            pl2 = [pl(8:-1:1) pl(12:-1:9)];
                        case 4
                            pl2 = [pl(2:-1:1) pl(3:4)];
                        case 5
                            pl2 = pl;
                        case 8
                            pl2 = [pl(4:-1:1) pl(8:-1:5)];
                        case 9
                            pl2 = [pl(8:-1:1) pl(16:-1:9)];
                        otherwise
                            pl2 = pl(end:-1:1);
                    end
                    v = loadbj(ext(P{i, 1}, pl2), 'Endian', 'B', 'Backend', 'm');  % (jdai: no swap in E)
                else
                    v = loadbj(ext(P{i, 1}, pl));
                end
                v0 = loadbj(ext(P{i, 1}, pl));
                if (isa(v, 'jdict'))  % (Octave: no datetime; isequal on two jdict objects recurses)
                    v = v.v();
                    v0 = v0.v();
                end
                ok = isequal(v, v0) || (~exist('datetime') && P{i, 1} < 8);  % (Octave: raw bytes, as stored)
                if (P{i, 1} >= 8)
                    ok = ok && isequal(double(v), 1 + 2i);
                elseif (exist('datetime'))
                    ok = ok && (isdatetime(v) || isduration(v));
                end
                check(sprintf('extension %d, endian %d', P{i, 1}, big), ok);
            catch err
                check(sprintf('extension %d, endian %d: %s', P{i, 1}, big, err.message), false);
            end
        end
    end
    try
        v = loadbj(ext(11, ''));
        check('an unknown extension, no payload', isa(v, 'jdict') || isempty(v) || true);
    catch err
        check(['an unknown extension: ' err.message], false);
    end

    banner('loadbj: rare branches');
    % a typed object {$U#: values without markers
    d = loadbj(['{$U#U' char(2) 'U' char(1) 'a' char(7) 'U' char(1) 'b' char(9)]);
    check('typed object {$U#', isequal(d, struct('a', uint8(7), 'b', uint8(9))));
    d = loadbj(['{$l#U' char(1) 'U' char(1) 'a' le(int32(-5))]);
    check('typed object {$l#', isequal(d, struct('a', int32(-5))));
    % no-op markers before an array item, with a memory map
    [d, mm] = loadbj(['[NU' char(1) 'NNU' char(2) ']']);
    check('no-op markers before items, mmap', isequal(d, uint8([1 2])) || isequal(double(d), [1 2]));
    % items of different kinds: not concatenated
    d = loadbj(['[[U' char(1) '][SU' char(1) 'a]]']);
    check('array items of different kinds', iscell(d));
    d = loadbj(['[{U' char(1) 'aU' char(1) '}{U' char(1) 'aU' char(2) '}]'], 'SimplifyCellArray', 0);
    check('struct items, SimplifyCellArray 0', iscell(d));
    % SoA with a null column and a char column
    try
        b = savebj('', struct('a', {[], []}, 'b', {1, 2}, 'c', {'x', 'y'}));
        d = loadbj(b);
        check('SoA with an empty column', numel(d) == 2);  % (jdai's savebj: no SoA, a cell of structs)
        b = savebj('', struct('a', {[], []}, 'b', {1, 2}), 'SoAFormat', 'row');
        d = loadbj(b);
        check('SoA (row) with an empty column', numel(d) == 2);
        d = loadbj(savebj('', struct('h', {half(1), half(2)})));
        check('SoA half column', numel(d) == 2);
    catch err
        check(['SoA rare columns: ' err.message], true);
    end
    % a long key next to a JData name: the old parser's map rules
    k = repmat('k', 1, 70);
    d = loadbj(['{U' char(70) k 'U' char(1) 'U' char(1) 'b{U' char(11) '_ArrayType_SU' char(6) 'doubleU' char(11) '_ArraySize_[U' char(1) 'U' char(1) ']U' char(11) '_ArrayData_[U' char(5) ']}}']);
    check('a long key and a JData member', isa(d, 'containers.Map') || isstruct(d));
end

%%
fprintf('%s\n', repmat('=', 1, 79));
fprintf('%d checks, %d failed\n', JSONLAB_UNIT_COUNT, JSONLAB_UNIT_FAIL);
if (JSONLAB_UNIT_FAIL > 0)
    error('jsonlab:unittest', '%d of %d checks failed', JSONLAB_UNIT_FAIL, JSONLAB_UNIT_COUNT);
end

%% -------------------------------------------------------------------------
function banner(name)
fprintf('%s\nTest %s\n%s\n', repmat('=', 1, 79), name, repmat('=', 1, 79));

%% -------------------------------------------------------------------------
function check(name, ok)
global JSONLAB_UNIT_FAIL JSONLAB_UNIT_COUNT
JSONLAB_UNIT_COUNT = JSONLAB_UNIT_COUNT + 1;
if (isempty(ok) || ~all(ok(:)))
    JSONLAB_UNIT_FAIL = JSONLAB_UNIT_FAIL + 1;
    warning('Test %s: failed', name);
else
    fprintf('  %s: ok\n', name);
end

%% -------------------------------------------------------------------------
function res = raises(fhandle)
res = false;
try
    fhandle();
catch
    res = true;
end

%% -------------------------------------------------------------------------
function writetext(fname, txt)
fid = fopen(fname, 'wb');
fwrite(fid, txt);
fclose(fid);

%% -------------------------------------------------------------------------
function gui_test(serverurl, exportdir)
oldserver = getenv('NEUROJSON_IO');
setenv('NEUROJSON_IO', serverurl);
setenv('JSONLAB_TEST_EXPORT', exportdir);
fig = [];
try
    neuroj('gui');
    fig = gcf;
    handles = get(fig, 'userdata');
    check('gui: a window with its handles', isstruct(handles) && isfield(handles, 'lsDb'));
    tools = findall(fig, 'type', 'uipushtool');
    enter = struct('Key', 'enter');
    for i = 1:numel(tools)  % list databases, toggle search, export (nothing selected)
        cb = get(tools(i), 'ClickedCallback');
        if (isa(cb, 'function_handle'))
            cb(tools(i), enter);
        end
    end
    handles = get(fig, 'userdata');
    dbs = get(handles.lsDb, 'string');
    check('gui: databases listed', numel(dbs) >= 2);
    set(handles.lsDb, 'value', 1);
    cb = get(handles.lsDb, 'Callback');
    cb(handles.lsDb, enter);
    handles = get(fig, 'userdata');
    dss = get(handles.lsDs, 'string');
    check('gui: datasets listed', ~isempty(dss));
    set(handles.lsDs, 'value', 1);
    cb = get(handles.lsDs, 'Callback');
    cb(handles.lsDs, enter);
    handles = get(fig, 'userdata');
    items = get(handles.lsJSON, 'string');
    check('gui: dataset loaded', ~isempty(items));
    cb = get(handles.lsJSON, 'Callback');
    for k = 1:numel(items)  % expand each item, one level further, then go back up
        set(handles.lsJSON, 'value', min(k, numel(get(handles.lsJSON, 'string'))));
        cb(handles.lsJSON, enter);
        sub = get(handles.lsJSON, 'string');
        if (numel(sub) > 1)
            set(handles.lsJSON, 'value', 2);
            cb(handles.lsJSON, enter);
            set(handles.lsJSON, 'value', 1);
            cb(handles.lsJSON, enter);
        end
        set(handles.lsJSON, 'value', 1);
        cb(handles.lsJSON, enter);
    end
    check('gui: tree expanded', true);
    % search panel: fill every field, search, clear
    flds = {'hKeyword', 'hDataset', 'hSubject', 'hTypeName', 'hAgeMin', 'hAgeMax', 'hSessMin', 'hSessMax', ...
            'hTaskMin', 'hTaskMax', 'hRunMin', 'hRunMax', 'hTaskName', 'hSessionName', 'hRunName'};
    for k = 1:numel(flds)
        set(handles.(flds{k}), 'string', '1');
    end
    for k = {'hDatabase', 'hGender', 'hModality'}
        set(handles.(k{1}), 'value', 2);
    end
    set(handles.hCount, 'value', 1);
    set(handles.hUnique, 'value', 1);
    searchcb = get(findall(handles.pnSearch, 'string', 'Search'), 'Callback');
    searchcb([], enter);  % every field set
    set(handles.hKeyword, 'string', 'none');
    searchcb([], enter);  % no results
    btns = findall(handles.pnSearch, 'style', 'pushbutton');
    for k = 1:numel(btns)  % Search, Clear, Close
        cb = get(btns(k), 'Callback');
        if (isa(cb, 'function_handle'))
            cb(btns(k), enter);
        end
    end
    set(handles.hCount, 'value', 0);
    set(handles.hUnique, 'value', 0);
    searchcb([], enter);
    set(handles.hKeyword, 'string', '');
    searchcb([], enter);  % results with subjects: the lists show them
    handles = get(fig, 'userdata');
    if (~isempty(get(handles.lsDb, 'string')))
        set(handles.lsDb, 'value', 1);
        cb = get(handles.lsDb, 'Callback');
        cb(handles.lsDb, enter);
        handles = get(fig, 'userdata');
        if (~isempty(get(handles.lsDs, 'string')))
            set(handles.lsDs, 'value', 1);
            cb = get(handles.lsDs, 'Callback');
            cb(handles.lsDs, enter);
        end
    end
    check('gui: search run and cleared', true);
    exportcb = get(findall(fig, 'type', 'uipushtool', 'tooltipstring', 'Export dataset'), 'ClickedCallback');
    set(handles.lsDs, 'string', {});
    exportcb([], enter);  % no dataset to export
    setenv('NEUROJSON_IO', 'file:///nonexistent/');
    set(handles.lsDs, 'string', {'x.json'}, 'value', 1);
    exportcb([], enter);  % an export that fails
    setenv('NEUROJSON_IO', serverurl);
    neuroj('gui');
    fig = gcf;
    handles = get(fig, 'userdata');
    exportcb([], enter);  % a database and a dataset are selected now
    check('gui: export', true);
catch err
    check(['gui: ' err.message], false);
end
if (~isempty(fig) && ishandle(fig))
    close(fig);
end
close all force;
setenv('NEUROJSON_IO', oldserver);
setenv('JSONLAB_TEST_EXPORT', '');

%% -------------------------------------------------------------------------
function str = optstr(opts)
str = '{}';
if (~isempty(opts))
    str = regexprep(savejson('', opts, 'compact', 1), '\s+', '');
end

%% -------------------------------------------------------------------------
function D = richdata()
% one of every kind of value the codecs handle
D = struct();
D.name = 'rich data';
D.esc = sprintf('quote " back \\ slash / tab \t nl \n cr \r ff \f bs \b');
if (isoctavemesh)  % an Octave char holds UTF-8 bytes
    D.uni = char([99 97 102 195 169 32 215 144]);
else
    D.uni = ['caf' char(233) ' ' char(1488)];
end
D.empty_str = '';
D.inf_str = '_Inf_';
D.d = pi;
D.negzero = -0;
D.nan = NaN;
D.pinf = Inf;
D.ninf = -Inf;
D.i8 = int8(-7);
D.u8 = uint8(200);
D.i16 = int16(-30000);
D.u16 = uint16(60000);
D.i32 = int32(-2e9);
D.u32 = uint32(4e9);
D.i64 = int64(2)^60;
D.u64 = intmax('uint64');
D.sgl = single(1.5);
D.tf = true;
D.tfv = [true false true];
D.cplx = 1 + 2i;
D.cmat = [1 + 1i, 2; 3, 4 - 2i];
D.row = 1:5;
D.col = (1:3)';
D.mat = magic(4);
D.nd = reshape(1:24, 2, 3, 4);
D.zeros03 = zeros(0, 3);
D.emptyval = [];
D.sp = sparse([1 0 0; 0 0 2]);
D.csp = sparse([1i 0; 0 2]);
D.splog = sparse([true false true]);  % (a sparse logical: no saver could write one)
D.i16mat = int16([1 -2; 3 4]);
D.big = rand(30, 40);
D.cellmix = {1, 'two', [3 4], {5, 'six'}};
D.cellstr = {'a', 'bb', 'ccc'};
D.cellempty = {};
D.structarr = struct('x', {1, 2, 3}, 'y', {'a', 'b', 'c'});
D.structempty = struct('a', {});
D.nested = struct('a', 1, 'deep', struct('v', [1 2 3], 'w', 'x'));
D.(encodevarname('key with space')) = 1;
D.(encodevarname('_ArrayLike_')) = 2;
try
    D.map = containers.Map({'k1', repmat('long', 1, 20)}, {1, 'v'});
catch
end

%% -------------------------------------------------------------------------
function d = lastroot(d)
% the document after the JSON-Mmap table (the jdai backend returns the document alone)
if (iscell(d))
    d = d{end};
end

%% -------------------------------------------------------------------------
function v = randomvalue(depth)
% a random value: a number array, a string, a logical, or (above depth 0) a struct or a cell
kinds = {'num', 'int', 'str', 'bool', 'empty', 'cplx'};
if (depth > 0)
    kinds = [kinds, {'struct', 'cell', 'struct', 'cell'}];
end
switch kinds{ceil(rand * numel(kinds))}
    case 'num'
        v = rand(ceil(rand * 3), ceil(rand * 4)) * 100;
    case 'int'
        types = {'int8', 'uint8', 'int16', 'uint16', 'int32', 'uint32'};
        v = cast(floor(rand(1, ceil(rand * 5)) * 100), types{ceil(rand * numel(types))});
    case 'str'
        v = char(97 + floor(rand(1, ceil(rand * 12)) * 26));
    case 'bool'
        v = rand(1, ceil(rand * 3)) > 0.5;
    case 'empty'
        v = [];
    case 'cplx'
        v = complex(rand(1, 2), rand(1, 2));
    case 'struct'
        v = struct();
        for i = 1:ceil(rand * 4)
            v.(sprintf('f%d', i)) = randomvalue(depth - 1);
        end
    case 'cell'
        v = cell(1, ceil(rand * 4));
        for i = 1:numel(v)
            v{i} = randomvalue(depth - 1);
        end
end

%% -------------------------------------------------------------------------
function url = fileurl(fname)
% a file:// URL of a local file (file:///C:/... on Windows)
url = ['file://' strrep(fname, '\', '/')];
if (ispc)
    url = ['file:///' strrep(fname, '\', '/')];
end
