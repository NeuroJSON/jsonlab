function varargout = identitydecode(varargin)
%
% output = identitydecode(input)
%    or
% output = identitydecode(input, info)
%
% The "identity" codec of JData: the bytes, unchanged; with info (from identityencode),
% the original class and size are restored
%
% author: Qianqian Fang (q.fang <at> neu.edu)
%
% input:
%      input: a byte stream, as a uint8 or char vector
%      info: (optional) a struct with fields type and size (from identityencode)
%
% output:
%      output: the bytes as a uint8 row, or the restored array when info is given
%
% examples:
%      [bytes, info] = identityencode(eye(10));
%      orig = identitydecode(bytes, info);
%
% license:
%     BSD or GPL version 3, see LICENSE_{BSD,GPLv3}.txt files for details
%
% -- this function is part of JSONLab toolbox (http://neurojson.org/jsonlab)
%

if (nargin == 0)
    error('you must provide at least 1 input');
end

output = reshape(uint8(varargin{1}), 1, []);
if (nargin > 1 && isstruct(varargin{2}) && isfield(varargin{2}, 'type'))
    info = varargin{2};
    if (strcmp(info.type, 'logical'))
        output = logical(output);
    elseif (strcmp(info.type, 'char'))
        output = char(output);
    else
        output = typecast(output, info.type);
    end
    if (isfield(info, 'size'))
        output = reshape(output, info.size);
    end
end
varargout{1} = output;
