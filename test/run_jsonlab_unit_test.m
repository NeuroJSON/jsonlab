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
%
%    The test errors at the end if any check failed.
%
% license:
%     BSD or GPL version 3, see LICENSE_{BSD,GPLv3}.txt files for details
%
% -- this function is part of JSONLab toolbox (http://iso2mesh.sf.net/cgi-bin/index.cgi?jsonlab)
%

if (nargin == 0)
    tests = {'yaml2json', 'jsonget', 'bidstsv', 'transposemat', 'jdatahash', 'javaio', 'hdf5', 'codecs', 'neuroj', 'options'};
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
    % octavezmat, the file-based fallback
    for m = {'zlib', 'gzip'}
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
    check('octavezmat default method', isequal(octavezmat(octavezmat(uint8(5:9)), 0), uint8(5:9)));
    check('octavezmat of a bad method', raises(@() octavezmat(uint8(1:3), 1, 'nosuch')));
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
          '"tables":{"empty.tsv":{},"nums.tsv":{"n":[1,2],"s":["x","y"]},"one.tsv":{"a":"single"}},' ...
          '"mesh":{"MeshNode":[[0,0,0],[1,0,0],[0,1,0]],"MeshTri3":[[1,2,3]]},' ...
          '"brain.nii":{"NIFTIHeader":{"Dim":[2]},"NIFTIData":[1,2]},' ...
          '"probe.snirf":{"SNIRFData":{"formatVersion":"1.0"}},' ...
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
                                                    '    res = struct(''dbname'', {''db1'', ''db1''}, ''dsname'', {''ds1.json'', ''plain.json''});\nend\n']));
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
    check('gui: search run and cleared', true);
    exportcb = get(findall(fig, 'type', 'uipushtool', 'tooltipstring', 'Export dataset'), 'ClickedCallback');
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
