function varargout = gzipdecode(varargin)
%
% output = gzipdecode(input)
%    or
% output = gzipdecode(input,info)
%
% Decompressing a GZIP-compressed byte-stream to recover the original data
% This function uses, in this order, the jdai MEX file
% (https://github.com/NeuroJSON/jdai) or the ZMat toolbox
% (https://github.com/NeuroJSON/zmat) when installed, else JVM in MATLAB,
% else a pure-MATLAB/Octave fallback
%
% Copyright (c) 2012, Kota Yamaguchi
% URL: https://www.mathworks.com/matlabcentral/fileexchange/39526-byte-encoding-utilities
%
% Modified by: Qianqian Fang (q.fang <at> neu.edu)
%
% input:
%      input: a string, int8/uint8 vector or numerical array to store the GZIP-compressed data
%      info (optional): a struct produced by the zmat/gzipencode function during
%            compression; if not given, the inputs/outputs will be treated as a
%            1-D vector
%
% output:
%      output: the decompressed byte stream stored in a uint8 vector; if info is
%            given, output will restore the original data's type and dimensions
%
% examples:
%      [bytes, info]=gzipencode(eye(10));
%      orig=gzipdecode(bytes,info);
%
% license:
%     BSD or GPL version 3, see LICENSE_{BSD,GPLv3}.txt files for details
%
% -- this function is part of JSONLab toolbox (http://neurojson.org/jsonlab)
%

if (nargin == 0)
    error('you must provide at least 1 input');
end

% Use jdai (its MEX file) first when it is on the path (https://github.com/NeuroJSON/jdai):
% the fastest, inflating block-parallel streams on several threads
if (exist('jdai_mex', 'file') == 3)
    try
        input = varargin{1};
        if (ischar(input) || islogical(input))
            input = uint8(input);
        end
        varargout{1} = jdai.unzip(input, 'gzip');
        if (nargin > 1 && isstruct(varargin{2}) && isfield(varargin{2}, 'type'))
            if (strcmp(varargin{2}.type, 'char'))
                varargout{1} = char(varargout{1});
            else
                varargout{1} = typecast(varargout{1}, varargin{2}.type);
            end
            varargout{1} = reshape(varargout{1}, varargin{2}.size);
        end
        return
    catch
        % jdai failed; fall through to ZMat, Java or the pure-MATLAB/Octave fallback
    end
end

% Use the ZMat toolbox next when available: it is faster than Java and, for
% compression, deflates blocks on several threads (still one standard stream)
nozmat = getvarfrom({'caller', 'base'}, 'NO_ZMAT');

if ((exist('zmat', 'file') == 2 || exist('zmat', 'file') == 3) && (isempty(nozmat) || nozmat == 0))
    try
        if (nargin > 1)
            ischr = (isstruct(varargin{2}) && isfield(varargin{2}, 'type') && strcmp(varargin{2}.type, 'char'));
            if (ischr)
                varargin{2}.type = 'uint8';  % zmat stores char as uint8
            end
            [varargout{1:nargout}] = zmat(varargin{1}, varargin{2:end});
            if (ischr)
                varargout{1} = char(varargout{1});
            end
        else
            [varargout{1:nargout}] = zmat(varargin{1}, 0, 'gzip', varargin{2:end});
        end
        return
    catch
        % zmat is on path but its zipmat MEX is missing or failed;
        % fall through to Java or the pure-MATLAB/Octave fallback
    end
end

% Try built-in JVM-based gzip when neither jdai nor ZMat is available and Java is
if (jdhasjava)
    try
        rawinput = varargin{1};
        if (ischar(rawinput) || islogical(rawinput))
            rawinput = uint8(rawinput);
        end
        input = typecast(rawinput(:)', 'uint8');

        % gzip has no OutputStream-shaped decompressor in the JDK, so the
        % payload has to be pulled out of a GZIPInputStream; jdjavawrite
        % marshals the compressed bytes in and jdjavaread pulls the
        % decompressed bytes out, each in bulk where the runtime allows it
        inputBaos = javaObject('java.io.ByteArrayOutputStream', numel(input));
        jdjavawrite(inputBaos, input);
        bais = javaObject('java.io.ByteArrayInputStream', inputBaos.toByteArray());
        gzip = javaObject('java.util.zip.GZIPInputStream', bais);
        varargout{1} = reshape(jdjavaread(gzip), 1, []);  % a row, as ZMat and zlibdecode
        gzip.close();

        if (nargin > 1 && isstruct(varargin{2}) && isfield(varargin{2}, 'type'))
            inputinfo = varargin{2};
            if (strcmp(inputinfo.type, 'logical'))  % (typecast takes neither)
                varargout{1} = logical(varargout{1});
            elseif (strcmp(inputinfo.type, 'char'))
                varargout{1} = char(varargout{1});
            else
                varargout{1} = typecast(varargout{1}, inputinfo.type);
            end
            varargout{1} = reshape(varargout{1}, inputinfo.size);
        end
        return
    catch
        % JVM-based gzip failed; fall through to octavezmat
    end
end

% Final fallback: pure-MATLAB/Octave implementation
if (nargin > 1)
    [varargout{1:nargout}] = octavezmat(varargin{1}, varargin{2}, 'gzip');
else
    [varargout{1:nargout}] = octavezmat(varargin{1}, 0, 'gzip');
end
