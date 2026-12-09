function json = jsonget(fname, mmap, varargin)
%
% json=jsonget(data,'$.jsonpath1','$.jsonpath2',...)
%   or
% json=jsonget(filename,mmap,'$.jsonpath1','$.jsonpath2',...)
%
% Fast reading of JSON data records using memory-map (mmap) returned by
% loadjson and JSONPath-like keys
%
% authors:Qianqian Fang (q.fang <at> neu.edu)
% initially created on 2022/02/02
%
% input:
%      data: a struct, cell, or any other matlab variable
%      filename: a JSON/BJData/UBJSON string or stream, or a file name
%      mmap: memory-map returned by loadjson/loadbj of the same data
%            important: mmap must be produced from the same file/string,
%            otherwise calling this function may cause data corruption
%      '$.jsonpath1,2,3,...':  a series of strings in the form of JSONPath
%            as the key to each of the record to be retrieved; if no paths
%            are given, all items in mmap are retrieved
%
% output:
%      json: a cell array, made of elements {'$.jsonpath_i',json_string_i}
%
% examples:
%      str='[[1,2],"a",{"c":2}]{"k":"test"}';
%      [dat, mmap]=loadjson(str);
%      savejson('',dat,'filename','mydata.json','compact',1);
%      json=jsonget(str,mmap,'$[0]','$[2].c')
%      json=jsonget('mydata.json',mmap,'$[0]','$[2].c')
%
% license:
%     BSD or GPL version 3, see LICENSE_{BSD,GPLv3}.txt files for details
%
% -- this function is part of JSONLab toolbox (http://neurojson.org/jsonlab)
%

if (ischar(fname) || isa(fname, 'string'))
    if (regexp(fname, '^\s*[\[\{][\s\S]*[\]\}]\s*$', 'once'))
        inputstr = fname;
    elseif (~exist('memmapfile', 'file'))
        if (exist(fname, 'file'))
            try
                fid = fopen(fname, 'rb');
            catch
            end
        end
    end
end

if (iscell(mmap))
    mmap = [mmap{:}];
    keylist = mmap(1:2:end);

    loc = 1:length(keylist);
    if (length(varargin) >= 1)
        [tf, loc] = ismember(varargin, keylist);
        if (any(tf))
            keylist = keylist(loc);
        else
            keylist = {};
        end
    end
else
    keylist = [{mmap}, varargin{:}];
end

json = cell(1, length(keylist));

if (isstruct(fname) || iscell(fname) || isa(fname, 'table') || isa(fname, 'containers.Map') || ...
    isa(fname, 'jdict'))  % was isa(input, ...): input() is MATLAB's keyboard prompt
    for i = 1:length(keylist)
        json{i} = jsonpath(fname, keylist{i});
    end
    if (length(json) == 1)
        json = json{1};
    end
    return
end

for i = 1:length(keylist)
    bmap = mmap{loc(i) * 2};
    rec = {'uint8', [1, bmap(2)],  'x'};
    if (exist('inputstr', 'var'))
        json{i} = {keylist{i}, inputstr(bmap(1):bmap(1) + bmap(2) - 1)};
    else
        if (exist('fid', 'var') && fid >= 0)
            fseek(fid, bmap(1) - 1, -1);  % bmap(1) is 1-based, as jsonset uses it
            json{i} = {keylist{i}, fread(fid, bmap(2), 'uint8=>char')'};  % bmap(2) bytes, not bmap(1)
        else
            fmap = memmapfile(fname, 'writable', false, 'offset', bmap(1) - 1, 'format', rec);
            json{i} = {keylist{i}, char(fmap.Data(1).x)};
        end
    end
end

if (exist('fid', 'var') && fid > 0)
    fclose(fid);
end
